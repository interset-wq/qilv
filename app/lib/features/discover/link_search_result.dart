import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/online_controller.dart';
import '../online/online_common.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'discover_widgets.dart';

/// Inline result for a share link pasted directly into the Discover search box.
class LinkSearchResult extends StatelessWidget {
  const LinkSearchResult({
    super.key,
    required this.parsed,
    required this.compact,
  });

  final ParsedSourceLink parsed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final playlist = parsed.playlist;
    final collection = parsed.isCollection || parsed.tracks.length > 1;
    final sourceName =
        context.read<OnlineController>().sourceById(parsed.source)?.name ??
        parsed.source;
    final title = _title(playlist);
    return ListView(
      padding: const EdgeInsets.only(bottom: 22),
      children: [
        QilvSectionHeading(
          title: collection ? '解析到的${parsed.isAlbum ? '专辑' : '歌单'}' : '解析到的单曲',
          meta: sourceName.isEmpty ? '分享链接' : sourceName,
        ),
        SizedBox(height: compact ? 12 : 14),
        if (collection)
          RemoteCollectionHero(
            title: title,
            sourceId: parsed.source,
            tracks: parsed.tracks,
            playlist: playlist,
            album: parsed.isAlbum,
            compact: compact,
          )
        else if (parsed.tracks.isNotEmpty)
          _surface(
            context,
            RemoteTrackRow(
              track: parsed.tracks.first,
              onTap: () => playRemoteTracks(
                context,
                parsed.tracks,
                title: title,
                sourceId: parsed.source,
                kind: parsed.isAlbum
                    ? PlaylistKind.album
                    : PlaylistKind.remotePlaylist,
              ),
            ),
          ),
        if (collection && parsed.tracks.isNotEmpty) ...[
          SizedBox(height: compact ? 18 : 20),
          QilvSectionHeading(title: '曲目', meta: '${parsed.tracks.length} 首'),
          const SizedBox(height: 8),
          _surface(
            context,
            ClipRRect(
              borderRadius: BorderRadius.circular(compact ? 22 : 15),
              child: Column(
                children: [
                  for (var i = 0; i < parsed.tracks.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    RemoteTrackRow(
                      track: parsed.tracks[i],
                      onTap: () => playRemoteTracks(
                        context,
                        parsed.tracks,
                        startIndex: i,
                        title: title,
                        sourceId: parsed.source,
                        kind: parsed.isAlbum
                            ? PlaylistKind.album
                            : PlaylistKind.remotePlaylist,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.verified_user_outlined,
              size: 15,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '链接解析只读取目录信息；播放、下载与导入按当前音源与账号权限分别判断。',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _title(RemotePlaylist? playlist) {
    if (playlist != null && playlist.name.trim().isNotEmpty) {
      return playlist.name;
    }
    if (parsed.tracks.length == 1) return parsed.tracks.first.name;
    if (parsed.isAlbum) return '解析到的专辑';
    return '解析到的歌单';
  }

  Widget _surface(BuildContext context, Widget child) {
    if (!compact) {
      return QilvPanel(padding: EdgeInsets.zero, radius: 15, child: child);
    }
    return QilvMobileCard(padding: EdgeInsets.zero, radius: 22, child: child);
  }
}

/// Error state for link parsing inside the Discover search flow.
class LinkSearchError extends StatelessWidget {
  const LinkSearchError({
    super.key,
    required this.message,
    required this.onlineEnabled,
    required this.onRetry,
    required this.onEnable,
  });

  final String message;
  final bool onlineEnabled;
  final VoidCallback onRetry;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(top: 4),
      children: [
        QilvErrorBanner(message: message, onRetry: onRetry),
        if (!onlineEnabled) ...[
          const SizedBox(height: 12),
          QilvNoteCard(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            icon: Icons.lock_outline_rounded,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '链接解析需要先开启在线功能。',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                ),
                TextButton(onPressed: onEnable, child: const Text('开启')),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
