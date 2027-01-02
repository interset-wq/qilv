import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/lyrics_source.dart';
import '../../core/models.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import 'synced_lyrics.dart';
import 'track_actions.dart';
import 'track_conversion.dart';
import 'track_metadata_actions.dart';
import 'track_organize_actions.dart';
import 'track_tag_actions.dart';
import '../shared/cover_art.dart';
import '../shared/playlist_index_label.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({
    required this.track,
    required this.queue,
    this.index,
    this.onRemoveFromPlaylist,
    this.reorderHandle,
    super.key,
  });

  final LocalTrack track;
  final List<LocalTrack> queue;
  final int? index;
  final VoidCallback? onRemoveFromPlaylist;
  final Widget? reorderHandle;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final library = context.read<LibraryController>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        final showAlbum = constraints.maxWidth >= 620;
        return Selector<PlayerController, LocalTrack?>(
          selector: (_, value) => value.current,
          builder: (context, current, _) {
            final isCurrent = samePlaybackTrack(current, track);
            final theme = Theme.of(context);
            return Material(
              color: isCurrent
                  ? theme.colorScheme.primaryContainer.withValues(alpha: .55)
                  : Colors.transparent,
              child: InkWell(
                onTap: () => player.playTrack(track, from: queue),
                onDoubleTap: () => player.playTrack(track, from: queue),
                child: SizedBox(
                  height: compact ? 72 : 61,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 13),
                    child: Row(
                      children: [
                        if (!compact) ...[
                          if (isCurrent)
                            SizedBox(
                              width: 32,
                              child: Icon(
                                Icons.graphic_eq_rounded,
                                size: 17,
                                color: theme.colorScheme.primary,
                              ),
                            )
                          else if (index == null)
                            SizedBox(
                              width: 32,
                              child: Center(
                                child: Text(
                                  '—',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            )
                          else
                            PlaylistIndexLabel(
                              value: index!,
                              pad: true,
                              width: 32,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(width: 8),
                        ],
                        QilvTrackCover(track: track, size: compact ? 48 : 36),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 5,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: compact ? 14 : 12,
                                  fontWeight: FontWeight.w600,
                                  color: isCurrent
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                              SizedBox(height: compact ? 5 : 4),
                              Text(
                                track.subtitle.isEmpty
                                    ? track.filename
                                    : track.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: compact ? 12 : 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (showAlbum)
                          Expanded(
                            flex: 3,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: Text(
                                track.album.isEmpty ? '—' : track.album,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: compact ? 32 : 42,
                          child: Text(
                            track.durationLabel,
                            textAlign: TextAlign.right,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: compact ? 10 : 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (!track.isRemote)
                          IconButton(
                            tooltip: track.favorite ? '取消收藏' : '加入收藏',
                            onPressed: () => library.toggleFavorite(track),
                            icon: Icon(
                              track.favorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 19,
                              color: track.favorite
                                  ? const Color(0xFFD27D79)
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            constraints: BoxConstraints.tightFor(
                              width: compact ? 38 : 34,
                              height: compact ? 38 : 34,
                            ),
                          ),
                        SizedBox(
                          width: compact ? 36 : 34,
                          height: 36,
                          child: PopupMenuButton<int>(
                            tooltip: '更多操作',
                            padding: EdgeInsets.zero,
                            iconSize: 20,
                            position: PopupMenuPosition.under,
                            onSelected: (value) async {
                              if (value == 1) {
                                await player.playNext(track);
                                if (context.mounted) {
                                  _toast(context, '已设为下一首播放');
                                }
                              } else if (value == 5) {
                                await player.addToQueue([track]);
                                if (context.mounted) {
                                  _toast(context, '已加入播放队列');
                                }
                              } else if (value == 2) {
                                await addTrackToPlaylist(context, track);
                              } else if (value == 3) {
                                await editLocalTrackMetadata(context, track);
                              } else if (value == 4) {
                                _showLyrics(context, track);
                              } else if (value == 6) {
                                onRemoveFromPlaylist?.call();
                              } else if (value == 7) {
                                await convertLocalTrackFile(context, track);
                              } else if (value == 8) {
                                await writeSingleTrackTags(context, track);
                              } else if (value == 9) {
                                await organizeSingleLocalTrack(context, track);
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 1,
                                child: Text('下一首播放'),
                              ),
                              const PopupMenuItem(
                                value: 5,
                                child: Text('加入播放队列'),
                              ),
                              if (!track.isRemote) ...[
                                const PopupMenuItem(
                                  value: 2,
                                  child: Text('加入歌单'),
                                ),
                                const PopupMenuItem(
                                  value: 3,
                                  child: Text('校准歌曲信息'),
                                ),
                                const PopupMenuItem(
                                  value: 4,
                                  child: Text('查看歌词'),
                                ),
                                const PopupMenuItem(
                                  value: 7,
                                  child: Text('转换格式并写入标签'),
                                ),
                                if (supportsLocalTagWriting(track))
                                  const PopupMenuItem(
                                    value: 8,
                                    child: Text('写入音频标签'),
                                  ),
                                if (supportsLocalFileOrganize(track))
                                  const PopupMenuItem(
                                    value: 9,
                                    child: Text('整理文件'),
                                  ),
                              ],
                              if (onRemoveFromPlaylist != null)
                                const PopupMenuItem(
                                  value: 6,
                                  child: Text('从歌单移除'),
                                ),
                            ],
                          ),
                        ),
                        if (reorderHandle != null) ...[
                          const SizedBox(width: 2),
                          reorderHandle!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showLyrics(BuildContext context, LocalTrack track) {
    final api = context.read<ApiClient>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${track.title} · 歌词',
                        style: Theme.of(context).textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭歌词',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<String>(
                  future: loadLocalTrackLyrics(api, track.path),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Text('读取歌词失败：${friendlyError(snapshot.error!)}'),
                      );
                    }
                    final lyrics = (snapshot.data ?? '').trim();
                    if (lyrics.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            '未找到本地歌词。\n请把同名 .lrc 文件放在音频文件旁；Android SAF 文件夹曲目会读取同目录 .lrc，MediaStore 曲目暂不支持。',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ),
                      );
                    }
                    return Consumer<PlayerController>(
                      builder: (context, player, _) {
                        final isCurrent = player.current?.path == track.path;
                        return SyncedLyricsView(
                          rawLyrics: lyrics,
                          position: isCurrent ? player.position : Duration.zero,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
