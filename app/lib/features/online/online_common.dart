import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';
import '../discover/discover_widgets.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';

/// Converts a provider track into a queue entry that resolves its stream URL
/// on demand through [PlayerController.remoteResolver].
LocalTrack remoteQueueTrack(RemoteTrack track, {String quality = 'auto'}) =>
    LocalTrack(
      path: '',
      title: track.name,
      artist: track.artist,
      album: track.album,
      format: track.ext,
      size: 0,
      duration: track.duration,
      favorite: false,
      remoteSource: track.source,
      remoteId: track.id,
      remoteQuality: quality,
      remotePayload: track.toJson(),
    );

bool _onlineReady(BuildContext context) {
  final online = context.read<OnlineController>();
  if (online.online.enabled) return true;
  _toast(context, '请先在「音源与账号」中开启在线播放与下载。');
  return false;
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String sourceNameFor(BuildContext context, String sourceId) {
  final online = context.read<OnlineController>();
  return online.sourceById(sourceId)?.name ?? sourceId;
}

/// Plays a remote list in the shared player; each track resolves its stream
/// lazily when it becomes current.
Future<void> playRemoteTracks(
  BuildContext context,
  List<RemoteTrack> tracks, {
  String quality = 'auto',
}) async {
  if (tracks.isEmpty || !_onlineReady(context)) return;
  final items = [
    for (final track in tracks) remoteQueueTrack(track, quality: quality),
  ];
  await context.read<PlayerController>().playTrack(items.first, from: items);
}

Future<void> enqueueRemoteTracks(
  BuildContext context,
  List<RemoteTrack> tracks,
) async {
  if (tracks.isEmpty || !_onlineReady(context)) return;
  final items = [for (final track in tracks) remoteQueueTrack(track)];
  await context.read<PlayerController>().addToQueue(items);
  if (context.mounted) _toast(context, '已加入播放队列：${items.length} 首');
}

Future<void> downloadRemoteTracks(
  BuildContext context,
  List<RemoteTrack> tracks,
) async {
  if (tracks.isEmpty || !_onlineReady(context)) return;
  final online = context.read<OnlineController>();
  final result = await online.downloadTracks(tracks);
  if (!context.mounted) return;
  final extras = <String>[];
  if (result.failed > 0) extras.add('跳过或失败 ${result.failed} 首');
  _toast(
    context,
    '已加入下载队列：${result.queued} 首'
    '${extras.isEmpty ? '' : '（${extras.join('，')}）'}',
  );
}

Future<void> importRemoteCollection(
  BuildContext context, {
  required String name,
  required List<RemoteTrack> tracks,
}) async {
  if (tracks.isEmpty || !_onlineReady(context)) return;
  final trimmed = name.trim().isEmpty ? '导入的远程歌单' : name.trim();
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('导入为本地歌单？'),
      content: Text(
        '将创建本地歌单「$trimmed」，下载队列最多先加入 ${tracks.length.clamp(0, 50)} 首曲目；'
        '完成后下载的文件会自动加入该歌单。仅处理你有权访问的内容。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('创建并加入下载'),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return;
  final online = context.read<OnlineController>();
  try {
    final result = await online.importPlaylistFromRemote(
      name: trimmed,
      tracks: tracks,
    );
    if (!context.mounted) return;
    final parts = <String>[
      if (result.linked > 0) '已关联 ${result.linked} 首',
      if (result.queued > 0) '下载中 ${result.queued} 首',
      if (result.failed > 0) '跳过或失败 ${result.failed} 首',
    ];
    _toast(
      context,
      '本地歌单「${result.playlist.name}」已创建'
      '${parts.isEmpty ? '' : '：${parts.join('，')}'}',
    );
  } on ApiException catch (exception) {
    if (context.mounted) _toast(context, '创建歌单失败：${exception.friendlyMessage}');
  } catch (exception) {
    if (context.mounted) _toast(context, '创建歌单失败：$exception');
  }
}

String _formatTotalDuration(List<RemoteTrack> tracks) {
  final seconds = tracks.fold<int>(0, (sum, track) => sum + track.duration);
  if (seconds <= 0) return '';
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  if (hours > 0) return '约 $hours 小时 $minutes 分';
  return '约 ${(minutes < 1 ? 1 : minutes)} 分钟';
}

/// Collection header used by inline collection views and modal previews.
class RemoteCollectionHero extends StatelessWidget {
  const RemoteCollectionHero({
    super.key,
    required this.title,
    required this.sourceId,
    required this.tracks,
    this.playlist,
    this.album = false,
    this.compact = false,
  });

  final String title;
  final String sourceId;
  final List<RemoteTrack> tracks;
  final RemotePlaylist? playlist;
  final bool album;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sourceName = sourceNameFor(context, sourceId);
    final meta = <String>[
      if ((playlist?.creator ?? '').trim().isNotEmpty)
        '${playlist!.creator} 创建',
      if ((playlist?.trackCount ?? 0) > 0)
        '${playlist!.trackCount} 首'
      else
        '${tracks.length} 首',
      if (_formatTotalDuration(tracks).isNotEmpty) _formatTotalDuration(tracks),
      if ((playlist?.playCount ?? 0) > 0) '播放 ${playlist!.playCount}',
    ];
    final description = (playlist?.description ?? '').trim();
    final extras = playlist?.extra.entries.take(6).toList() ?? const [];
    if (compact) {
      final seed = (playlist?.id ?? '').isNotEmpty ? playlist!.id : title;
      final tags = <String>[
        if ((playlist?.trackCount ?? 0) > 0)
          '${playlist!.trackCount} 首'
        else if (tracks.isNotEmpty)
          '${tracks.length} 首',
        if (_formatTotalDuration(tracks).isNotEmpty)
          _formatTotalDuration(tracks),
        if ((playlist?.playCount ?? 0) > 0) '播放 ${playlist!.playCount}',
      ];
      return QilvMobileCard(
        padding: const EdgeInsets.all(16),
        radius: 26,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C303A), Color(0xFF172733), Color(0xFF2A5049)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 88,
                    height: 88,
                    child: (playlist?.cover ?? '').isNotEmpty
                        ? Image.network(
                            playlist!.cover,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => QilvCoverTile(
                              seed: seed,
                              size: 88,
                              radius: 18,
                              icon: album
                                  ? Icons.album_rounded
                                  : Icons.queue_music_rounded,
                            ),
                          )
                        : QilvCoverTile(
                            seed: seed,
                            size: 88,
                            radius: 18,
                            icon: album
                                ? Icons.album_rounded
                                : Icons.queue_music_rounded,
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$sourceName · ${album ? '专辑' : '歌单'}',
                        style: const TextStyle(
                          color: Color(0xFF8BD1C0),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                          letterSpacing: -.3,
                        ),
                      ),
                      if ((playlist?.creator ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          playlist!.creator,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .7),
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in tags)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  tag,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .86),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .62),
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: QilvMobilePrimaryButton(
                    label: '播放全部',
                    icon: Icons.play_arrow_rounded,
                    expanded: true,
                    onPressed: tracks.isEmpty
                        ? null
                        : () => playRemoteTracks(context, tracks),
                  ),
                ),
                const SizedBox(width: 8),
                _CompactHeroAction(
                  icon: Icons.queue_music_rounded,
                  label: '入队',
                  onTap: tracks.isEmpty
                      ? null
                      : () => enqueueRemoteTracks(context, tracks),
                ),
                _CompactHeroAction(
                  icon: Icons.playlist_add_rounded,
                  label: '导入',
                  onTap: tracks.isEmpty
                      ? null
                      : () => importRemoteCollection(
                          context,
                          name: title,
                          tracks: tracks,
                        ),
                ),
                _CompactHeroAction(
                  icon: Icons.download_rounded,
                  label: '下载',
                  onTap: tracks.isEmpty
                      ? null
                      : () => downloadRemoteTracks(context, tracks),
                ),
              ],
            ),
          ],
        ),
      );
    }
    final artSize = 112.0;
    return QilvPanel(
      padding: EdgeInsets.all(compact ? 14 : 18),
      radius: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(compact ? 10 : 13),
            child: SizedBox(
              width: artSize,
              height: artSize,
              child: (playlist?.cover ?? '').isNotEmpty
                  ? Image.network(
                      playlist!.cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => QilvCoverTile(
                        seed: playlist!.id.isNotEmpty ? playlist!.id : title,
                        size: artSize,
                        icon: Icons.album_rounded,
                      ),
                    )
                  : QilvCoverTile(
                      seed: (playlist?.id ?? '').isNotEmpty
                          ? playlist!.id
                          : title,
                      size: artSize,
                      icon: album
                          ? Icons.album_rounded
                          : Icons.queue_music_rounded,
                    ),
            ),
          ),
          SizedBox(width: compact ? 12 : 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$sourceName · ${album ? '专辑' : '歌单'}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: compact ? 17 : 20,
                    letterSpacing: -.5,
                  ),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    description,
                    maxLines: compact ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.55),
                  ),
                ],
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    children: [
                      for (final item in meta)
                        Text(
                          item,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ],
                if (extras.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      for (final entry in extras)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${entry.key}: ${entry.value}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 11),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    FilledButton.icon(
                      onPressed: tracks.isEmpty
                          ? null
                          : () => playRemoteTracks(context, tracks),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 17),
                      label: const Text('播放全部'),
                    ),
                    OutlinedButton.icon(
                      onPressed: tracks.isEmpty
                          ? null
                          : () => enqueueRemoteTracks(context, tracks),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                      ),
                      icon: const Icon(Icons.queue_music_rounded, size: 16),
                      label: const Text('加入队列'),
                    ),
                    OutlinedButton.icon(
                      onPressed: tracks.isEmpty
                          ? null
                          : () => importRemoteCollection(
                              context,
                              name: title,
                              tracks: tracks,
                            ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                      ),
                      icon: const Icon(Icons.playlist_add_rounded, size: 16),
                      label: const Text('导入到本地歌单'),
                    ),
                    OutlinedButton.icon(
                      onPressed: tracks.isEmpty
                          ? null
                          : () => downloadRemoteTracks(context, tracks),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('下载'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactHeroAction extends StatelessWidget {
  const _CompactHeroAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.white.withValues(alpha: .12),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 44,
                child: Icon(
                  icon,
                  size: 21,
                  color: onTap == null
                      ? Colors.white.withValues(alpha: .3)
                      : Colors.white.withValues(alpha: .92),
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .72),
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a scrollable collection preview with metadata and provider tracks.
Future<void> showRemoteCollectionSheet(
  BuildContext context, {
  required String title,
  required String sourceId,
  required List<RemoteTrack> tracks,
  RemotePlaylist? playlist,
  bool album = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .84,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  RemoteCollectionHero(
                    title: title,
                    sourceId: sourceId,
                    tracks: tracks,
                    playlist: playlist,
                    album: album,
                  ),
                  const SizedBox(height: 12),
                  QilvPanel(
                    padding: EdgeInsets.zero,
                    radius: 15,
                    child: Column(
                      children: [
                        for (var i = 0; i < tracks.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          RemoteTrackRow(
                            track: tracks[i],
                            onTap: () =>
                                showRemoteTrackSheet(sheetContext, tracks[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
