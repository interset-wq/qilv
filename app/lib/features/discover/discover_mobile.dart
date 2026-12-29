import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../shared/mobile_ui.dart';
import '../shell/shell_navigation.dart';
import 'discover_widgets.dart';
import 'remote_track_sheet.dart';

/// Mobile recommendation feed: recommended playlists first, then hot songs,
/// with a non-duplicative entry to the synced lyrics screen.
class DiscoverMobileFeed extends StatelessWidget {
  const DiscoverMobileFeed({
    super.key,
    required this.recommendedSourceName,
    required this.hotSongs,
    required this.hotSourceName,
    required this.hotLoading,
    required this.hotError,
    required this.recommended,
    required this.recommendedLoading,
    required this.recommendedError,
    required this.onRefresh,
    required this.onRefreshHot,
    required this.onRefreshRecommended,
    required this.onOpenPlaylist,
  });

  final String? recommendedSourceName;
  final List<RemoteTrack> hotSongs;
  final String? hotSourceName;
  final bool hotLoading;
  final String? hotError;
  final List<RemotePlaylist> recommended;
  final bool recommendedLoading;
  final String? recommendedError;
  final Future<void> Function() onRefresh;
  final VoidCallback onRefreshHot;
  final VoidCallback onRefreshRecommended;
  final ValueChanged<RemotePlaylist> onOpenPlaylist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showRecommended =
        recommendedLoading ||
        recommended.isNotEmpty ||
        recommendedError != null ||
        recommendedSourceName != null;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          if (showRecommended) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: QilvMobileSectionTitle(
                title: '为你推荐',
                subtitle: recommendedSourceName,
                actionLabel: '分类歌单',
                onAction: () =>
                    ShellScope.of(context).navigate(ShellScreen.collections),
              ),
            ),
            const SizedBox(height: 10),
            _recommendedSection(context, theme),
            const SizedBox(height: 22),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: QilvMobileSectionTitle(
              title: '此刻热听',
              subtitle: hotSourceName,
              actionLabel: '刷新',
              actionIcon: Icons.refresh_rounded,
              onAction: hotLoading ? null : onRefreshHot,
            ),
          ),
          const SizedBox(height: 6),
          _hotSongs(context, theme),
          const SizedBox(height: 16),
          const DiscoverLyricsEntry(compact: true),
        ],
      ),
    );
  }

  Widget _recommendedSection(BuildContext context, ThemeData theme) {
    if (recommendedLoading && recommended.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (recommendedError != null && recommended.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '推荐歌单暂时不可用：$recommendedError',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: recommendedLoading ? null : onRefreshRecommended,
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (recommended.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          '这个音源暂时没有返回推荐歌单，稍后刷新或切换音源试试。',
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
        ),
      );
    }
    final items = recommended.take(8).toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 13,
        childAspectRatio: .68,
      ),
      itemBuilder: (context, index) => RemotePlaylistCard(
        playlist: items[index],
        onTap: () => onOpenPlaylist(items[index]),
      ),
    );
  }

  Widget _hotSongs(BuildContext context, ThemeData theme) {
    if (hotError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hotError!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: hotLoading ? null : onRefreshHot,
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (hotSongs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: hotLoading
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  '暂时没有热歌数据，稍后再来看看。',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < hotSongs.length && i < 5; i++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${i + 1}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: i == 0
                        ? theme.colorScheme.primary
                        : (i < 3
                              ? const Color(0xFFC97E62)
                              : theme.colorScheme.onSurfaceVariant.withValues(
                                  alpha: .65,
                                )),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: RemoteTrackRow(
                  track: hotSongs[i],
                  onTap: () => showRemoteTrackSheet(context, hotSongs[i]),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
