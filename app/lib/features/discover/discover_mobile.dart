import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../online/online_common.dart';
import '../shared/mobile_ui.dart';
import '../shell/shell_navigation.dart';
import 'discover_widgets.dart';

/// Mobile recommendation feed: multi-source recommended playlists first, then
/// multi-source hot songs, with provider filters and a lyrics entry.
class DiscoverMobileFeed extends StatelessWidget {
  const DiscoverMobileFeed({
    super.key,
    required this.recommendedSources,
    required this.recommendedFilter,
    required this.recommendedSourceLabel,
    required this.recommended,
    required this.recommendedLoading,
    required this.recommendedError,
    required this.onSelectRecommendedSource,
    required this.hotSources,
    required this.hotFilter,
    required this.hotSourceLabel,
    required this.hotSongs,
    required this.hotLoading,
    required this.hotError,
    required this.hotSourceNames,
    required this.onSelectHotSource,
    required this.onRefresh,
    required this.onRefreshHot,
    required this.onRefreshRecommended,
    required this.onOpenPlaylist,
  });

  final List<MusicSource> recommendedSources;
  final String recommendedFilter;
  final String recommendedSourceLabel;
  final List<RemotePlaylist> recommended;
  final bool recommendedLoading;
  final String recommendedError;
  final ValueChanged<String> onSelectRecommendedSource;
  final List<MusicSource> hotSources;
  final String hotFilter;
  final String hotSourceLabel;
  final List<RemoteTrack> hotSongs;
  final bool hotLoading;
  final String hotError;
  final Map<String, String> hotSourceNames;
  final ValueChanged<String> onSelectHotSource;
  final Future<void> Function() onRefresh;
  final VoidCallback onRefreshHot;
  final VoidCallback onRefreshRecommended;
  final ValueChanged<RemotePlaylist> onOpenPlaylist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showRecommended =
        recommendedLoading ||
        recommendedSources.isNotEmpty ||
        recommended.isNotEmpty ||
        recommendedError.isNotEmpty;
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
                subtitle: recommendedSourceLabel.isEmpty
                    ? null
                    : recommendedSourceLabel,
                actionLabel: '分类歌单',
                onAction: () =>
                    ShellScope.of(context).navigate(ShellScreen.collections),
              ),
            ),
            const SizedBox(height: 10),
            if (recommendedSources.length > 1) ...[
              DiscoverSourceFilter(
                sources: recommendedSources,
                selectedSourceId: recommendedFilter,
                onSelected: onSelectRecommendedSource,
              ),
              const SizedBox(height: 10),
            ],
            _recommendedSection(context, theme),
            const SizedBox(height: 22),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: QilvMobileSectionTitle(
              title: '此刻热听',
              subtitle: hotSourceLabel.isEmpty ? null : hotSourceLabel,
              actionLabel: '刷新',
              actionIcon: Icons.refresh_rounded,
              onAction: hotLoading ? null : onRefreshHot,
            ),
          ),
          const SizedBox(height: 10),
          if (hotSources.length > 1) ...[
            DiscoverSourceFilter(
              sources: hotSources,
              selectedSourceId: hotFilter,
              onSelected: onSelectHotSource,
            ),
            const SizedBox(height: 10),
          ],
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
    if (recommended.isEmpty) {
      if (recommendedError.isNotEmpty) {
        return Row(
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
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          '这个来源暂时没有返回推荐歌单，稍后刷新或切换来源试试。',
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: recommended.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 13,
            childAspectRatio: .68,
          ),
          itemBuilder: (context, index) => RemotePlaylistCard(
            playlist: recommended[index],
            onTap: () => onOpenPlaylist(recommended[index]),
          ),
        ),
        if (recommendedError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '部分来源加载失败：$recommendedError',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _hotSongs(BuildContext context, ThemeData theme) {
    if (hotError.isNotEmpty && hotSongs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '热歌暂时不可用：$hotError',
                maxLines: 3,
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
    final showSource = hotSources.length > 1 && hotFilter == 'all';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < hotSongs.length; i++)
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
                  sourceLabel: showSource
                      ? (hotSourceNames[hotSongs[i].source] ??
                            hotSongs[i].source)
                      : '',
                  onTap: () => playRemoteTracks(
                    context,
                    hotSongs,
                    startIndex: i,
                    title: '此刻热听',
                    sourceId: hotFilter == 'all' ? '' : hotFilter,
                  ),
                ),
              ),
            ],
          ),
        if (hotError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '部分来源加载失败：$hotError',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
