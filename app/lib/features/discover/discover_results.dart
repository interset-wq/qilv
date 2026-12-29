import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/discovery_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../online/online_common.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'discover_widgets.dart';
import 'link_search_result.dart';
import 'online_dialogs.dart';
import 'remote_track_sheet.dart';

/// Loads a remote playlist or album and previews it in the collection sheet.
Future<void> openRemotePlaylist(
  BuildContext context,
  RemotePlaylist playlist, {
  bool album = false,
}) async {
  final online = context.read<OnlineController>();
  final discovery = context.read<DiscoveryController>();
  final source = playlist.source.isNotEmpty
      ? playlist.source
      : (discovery.selectedSourceIds.isNotEmpty
            ? discovery.selectedSourceIds.first
            : (online.sources.isNotEmpty ? online.sources.first.id : ''));
  if (source.isEmpty) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    final songs = album
        ? await online.api.sourceAlbumSongs(
            source,
            playlist.id,
            cookie: online.cookieFor(source),
          )
        : await online.api.sourcePlaylistSongs(
            source,
            playlist.id,
            cookie: online.cookieFor(source),
          );
    if (!context.mounted) return;
    navigator.pop();
    if (songs.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(album ? '这个专辑是空的' : '这个歌单是空的')));
      return;
    }
    await showRemoteCollectionSheet(
      context,
      title: playlist.name.isEmpty ? '远程歌单' : playlist.name,
      sourceId: source,
      tracks: songs,
      playlist: playlist,
      album: album,
    );
  } catch (exception) {
    if (!context.mounted) return;
    navigator.pop();
    final message = exception is ApiException
        ? exception.friendlyMessage
        : '$exception';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Renders cross-source search results, inline link results, and loading states.
class DiscoverResultsView extends StatelessWidget {
  const DiscoverResultsView({
    super.key,
    required this.discovery,
    required this.online,
    this.emptyBuilder,
    this.onRetryLink,
  });

  final DiscoveryController discovery;
  final OnlineController online;
  final WidgetBuilder? emptyBuilder;
  final VoidCallback? onRetryLink;

  @override
  Widget build(BuildContext context) {
    if (discovery.linkParsing) {
      return const QilvLoadingView(label: '正在解析分享链接…');
    }
    final parsedLink = discovery.parsedLink;
    if (parsedLink != null) {
      return LinkSearchResult(
        parsed: parsedLink,
        compact: MediaQuery.sizeOf(context).width < 620,
      );
    }
    if (discovery.linkError != null) {
      return LinkSearchError(
        message: discovery.linkError!,
        onlineEnabled: online.online.enabled,
        onRetry: onRetryLink ?? () {},
        onEnable: () => showOnlineConsentDialog(context, online),
      );
    }
    final collectionMode = discovery.searchKind != SearchKind.song;
    final hasResults = collectionMode
        ? discovery.collectionGroups.isNotEmpty
        : discovery.groups.isNotEmpty;
    if (discovery.searching && !hasResults) {
      return const QilvLoadingView(label: '正在跨源搜索…');
    }
    if (!hasResults) {
      return emptyBuilder?.call(context) ?? const SizedBox.shrink();
    }
    if (collectionMode) return _collectionResults(context);
    final list = ListView(
      children: [
        QilvSectionHeading(
          title: '为你找到的旋律',
          meta: '${discovery.groups.length} 个来源',
        ),
        const SizedBox(height: 10),
        for (final group in discovery.groups)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _resultGroup(context, group),
          ),
        const SizedBox(height: 12),
      ],
    );
    return _maybeAside(list);
  }

  Widget _collectionResults(BuildContext context) {
    final album = discovery.searchKind == SearchKind.album;
    final list = ListView(
      children: [
        QilvSectionHeading(
          title: album ? '为你找到的专辑' : '为你找到的歌单',
          meta: '${discovery.collectionGroups.length} 个来源',
        ),
        const SizedBox(height: 10),
        for (final group in discovery.collectionGroups)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _collectionGroup(context, group, album: album),
          ),
        const SizedBox(height: 12),
      ],
    );
    return _maybeAside(list);
  }

  Widget _maybeAside(Widget list) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 980) return list;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: list),
            const SizedBox(width: 20),
            const SizedBox(width: 245, child: DiscoverResultAside()),
          ],
        );
      },
    );
  }

  Widget _collectionGroup(
    BuildContext context,
    SourceCollectionResults group, {
    required bool album,
  }) {
    final theme = Theme.of(context);
    return QilvPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      radius: 15,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SourceMark(label: group.name, sourceId: group.source),
              const SizedBox(width: 9),
              Text(
                group.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  group.error.isNotEmpty
                      ? group.error
                      : group.skipped
                      ? (group.skipReason.isNotEmpty
                            ? group.skipReason
                            : '该音源不支持此搜索类型')
                      : '${group.playlists.length} 个${album ? '专辑' : '歌单'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: group.error.isNotEmpty
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (!group.skipped && group.error.isEmpty && group.playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('这个音源没有匹配结果', style: theme.textTheme.bodySmall),
            ),
          if (group.playlists.isNotEmpty) ...[
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth < 380
                    ? 2
                    : (constraints.maxWidth < 700 ? 3 : 4);
                final cardWidth =
                    (constraints.maxWidth - (cols - 1) * 10) / cols;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final playlist in group.playlists.take(24))
                      SizedBox(
                        width: cardWidth,
                        child: RemotePlaylistCard(
                          playlist: playlist,
                          onTap: () => openRemotePlaylist(
                            context,
                            playlist,
                            album: album,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _resultGroup(BuildContext context, SourceResults group) {
    final theme = Theme.of(context);
    return QilvPanel(
      padding: EdgeInsets.zero,
      radius: 15,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  SourceMark(label: group.name, sourceId: group.source),
                  const SizedBox(width: 9),
                  Text(
                    group.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      group.error.isNotEmpty
                          ? group.error
                          : '${group.tracks.length} 首',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: group.error.isNotEmpty
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (group.tracks.isEmpty && group.error.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('这个音源没有匹配结果'),
                ),
              ),
            if (group.tracks.isNotEmpty) ...[
              const Divider(height: 1),
              for (var i = 0; i < group.tracks.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                RemoteTrackRow(
                  track: group.tracks[i],
                  onTap: () => showRemoteTrackSheet(context, group.tracks[i]),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
