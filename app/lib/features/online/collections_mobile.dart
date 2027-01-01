import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../discover/discover_widgets.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Mobile playlist browser: source pills, a native segmented switch, category
/// pills, and a two-column borderless playlist grid.
class MobileCollectionsView extends StatelessWidget {
  const MobileCollectionsView({
    super.key,
    required this.sources,
    required this.sourceId,
    required this.categories,
    required this.selectedCategory,
    required this.playlists,
    required this.loading,
    this.loadingMore = false,
    this.hasMore = false,
    this.loadMoreError,
    required this.error,
    required this.enabled,
    required this.onEnable,
    required this.onSelectSource,
    required this.onSelectCategory,
    required this.onRefresh,
    required this.onOpenPlaylist,
    this.onLoadMore,
  });

  final List<MusicSource> sources;
  final String? sourceId;
  final List<PlaylistCategory> categories;
  final PlaylistCategory? selectedCategory;
  final List<RemotePlaylist> playlists;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final String? loadMoreError;
  final String? error;
  final bool enabled;
  final VoidCallback onEnable;
  final ValueChanged<String> onSelectSource;
  final ValueChanged<PlaylistCategory> onSelectCategory;
  final Future<void> Function() onRefresh;
  final ValueChanged<RemotePlaylist> onOpenPlaylist;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < 480 &&
            hasMore) {
          onLoadMore?.call();
        }
        return false;
      },
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!enabled) ...[
                      QilvNoteCard(
                        icon: Icons.lock_outline_rounded,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '开启在线功能后即可浏览歌单与专辑。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonal(
                              onPressed: onEnable,
                              child: const Text('查看说明并开启'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (sources.isNotEmpty)
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: sources.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, index) {
                            final source = sources[index];
                            return QilvSourcePill(
                              label: source.name,
                              sourceId: source.id,
                              compact: true,
                              selected: sourceId == source.id,
                              onTap: () => onSelectSource(source.id),
                            );
                          },
                        ),
                      ),
                    if (categories.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: categories.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, index) {
                            final category = categories[index];
                            return QilvMobilePill(
                              label: category.name,
                              selected: selectedCategory?.id == category.id,
                              onTap: () => onSelectCategory(category),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (loading && playlists.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: QilvLoadingView(label: '正在读取歌单…'),
                      )
                    else if (error != null)
                      QilvErrorBanner(message: error!, onRetry: onRefresh)
                    else if (enabled &&
                        sourceId != null &&
                        playlists.isEmpty &&
                        !loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: QilvEmptyState(
                          icon: Icons.queue_music_rounded,
                          title: categories.isEmpty
                              ? '这个音源暂未返回分类歌单'
                              : '这个分类下暂时没有歌单',
                          message: '切换到其他来源或分类，或到「推荐」看看为你推荐的歌单。',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (enabled && playlists.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  itemCount: playlists.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 13,
                    childAspectRatio: .68,
                  ),
                  itemBuilder: (_, index) {
                    final playlist = playlists[index];
                    return RemotePlaylistCard(
                      playlist: playlist,
                      onTap: () => onOpenPlaylist(playlist),
                    );
                  },
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (enabled && playlists.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      if (loadingMore)
                        const Center(
                          child: SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else if (loadMoreError != null)
                        QilvErrorBanner(
                          message: '加载更多失败，请稍后重试',
                          onRetry: onLoadMore,
                        )
                      else if (hasMore)
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: onLoadMore,
                            icon: const Icon(
                              Icons.expand_more_rounded,
                              size: 18,
                            ),
                            label: const Text('加载更多'),
                          ),
                        )
                      else
                        Center(
                          child: Text(
                            '已加载全部 ${playlists.length} 个歌单',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 18),
                      Text(
                        '导入会创建本地歌单，并在下载完成后自动关联曲目。',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: .8,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
