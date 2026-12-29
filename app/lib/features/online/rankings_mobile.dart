import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../shared/cover_art.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Mobile rankings catalog: source pills and chart cards that open the same
/// full-screen detail page used by playlists.
class MobileRankingsView extends StatelessWidget {
  const MobileRankingsView({
    super.key,
    required this.sources,
    required this.selectedSource,
    required this.topLists,
    required this.loadingLists,
    required this.error,
    required this.enabled,
    required this.onEnable,
    required this.onSelectSource,
    required this.onRefresh,
    required this.onOpenList,
  });

  final List<MusicSource> sources;
  final String? selectedSource;
  final List<RemoteTopList> topLists;
  final bool loadingLists;
  final String? error;
  final bool enabled;
  final VoidCallback onEnable;
  final ValueChanged<String> onSelectSource;
  final Future<void> Function() onRefresh;
  final ValueChanged<RemoteTopList> onOpenList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          if (!enabled) ...[
            QilvNoteCard(
              icon: Icons.lock_outline_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '开启在线功能后即可查看各音源榜单。',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5),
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
                    selected: selectedSource == source.id,
                    onTap: () => onSelectSource(source.id),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),
          if (loadingLists && topLists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 38),
              child: QilvLoadingView(label: '正在读取榜单…'),
            )
          else if (error != null)
            QilvErrorBanner(message: error!, onRetry: onRefresh)
          else if (enabled && selectedSource == null && topLists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 26),
              child: QilvEmptyState(
                icon: Icons.leaderboard_outlined,
                title: '当前没有支持榜单的音源',
                message: '接入更多支持榜单的音源后，榜单会按来源出现在这里。',
              ),
            )
          else if (topLists.isNotEmpty) ...[
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: topLists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, index) {
                  final item = topLists[index];
                  return _ChartCard(item: item, onTap: () => onOpenList(item));
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '点击榜单进入详情页，查看完整曲目并播放、入队、导入或下载。',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .8),
              ),
            ),
          ] else if (selectedSource != null && !loadingLists)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: QilvEmptyState(
                icon: Icons.leaderboard_outlined,
                title: '这个音源暂未返回榜单',
                message: '可以切换其他来源，或下拉刷新。',
              ),
            ),
          const SizedBox(height: 12),
          Text(
            '榜单顺序与更新信息来自所选音源。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .8),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.item, required this.onTap});

  final RemoteTopList item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = [
      if (item.updateFrequency.isNotEmpty) item.updateFrequency,
      if (item.trackCount > 0) '${item.trackCount} 首',
    ].join(' · ');
    return Semantics(
      button: true,
      label: item.name,
      child: ExcludeSemantics(
        child: SizedBox(
          width: 172,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF243C46),
                      Color(0xFF1A2A34),
                      Color(0xFF365B52),
                    ],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.cover.isNotEmpty)
                      QilvCoverArt(
                        seed: item.id.isNotEmpty ? item.id : item.name,
                        size: 172,
                        radius: 18,
                        coverUrl: item.cover,
                        source: item.source,
                        icon: Icons.leaderboard_rounded,
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: .05),
                            Colors.black.withValues(alpha: .68),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 10,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .68),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Positioned(
                      right: 10,
                      top: 10,
                      child: Icon(
                        Icons.leaderboard_rounded,
                        size: 18,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
