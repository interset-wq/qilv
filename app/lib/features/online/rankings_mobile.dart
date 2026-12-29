import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../shared/cover_art.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Mobile rankings catalog: a vertical chart directory with cover, metadata,
/// and top-song previews. Tapping a card opens the shared detail page.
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
    required this.previews,
    required this.loadingPreviews,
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
  final Map<String, List<RemoteTrack>> previews;
  final Set<String> loadingPreviews;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '热门榜单',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.55,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '按音源浏览实时榜单，点击查看详情',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              QilvMobileIconButton(
                icon: Icons.refresh_rounded,
                tooltip: '刷新榜单',
                filled: true,
                size: 38,
                onPressed: enabled && !loadingLists ? () => onRefresh() : null,
              ),
            ],
          ),
          const SizedBox(height: 14),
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
          if (sources.isNotEmpty) ...[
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
          ],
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
            for (final item in topLists)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _RankingListCard(
                  item: item,
                  previews: previews[item.id] ?? const [],
                  loadingPreview: loadingPreviews.contains(item.id),
                  onTap: () => onOpenList(item),
                ),
              ),
            const SizedBox(height: 2),
            Text(
              '榜单顺序与更新信息来自所选音源；点击榜单可播放、入队、导入或下载。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                height: 1.5,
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
        ],
      ),
    );
  }
}

class _RankingListCard extends StatelessWidget {
  const _RankingListCard({
    required this.item,
    required this.previews,
    required this.loadingPreview,
    required this.onTap,
  });

  final RemoteTopList item;
  final List<RemoteTrack> previews;
  final bool loadingPreview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [
      if (item.updateFrequency.isNotEmpty) item.updateFrequency,
      if (item.trackCount > 0) '${item.trackCount} 首',
    ].join(' · ');
    final description = item.description.trim();
    return QilvMobileCard(
      padding: EdgeInsets.zero,
      radius: 22,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            QilvCoverArt(
              seed: item.id.isNotEmpty ? item.id : item.name,
              size: 104,
              radius: 18,
              coverUrl: item.cover,
              source: item.source,
              icon: Icons.leaderboard_rounded,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                            letterSpacing: -.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 19,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: .7,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (previews.isNotEmpty)
                    for (var index = 0; index < previews.length; index++)
                      _PreviewSongRow(song: previews[index], index: index)
                  else if (loadingPreview)
                    const _PreviewSkeleton()
                  else if (description.isNotEmpty)
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        height: 1.45,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    Text(
                      '查看完整榜单',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewSongRow extends StatelessWidget {
  const _PreviewSongRow({required this.song, required this.index});

  final RemoteTrack song;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = [
      song.name,
      song.artist,
    ].where((value) => value.trim().isNotEmpty).join(' - ');
    final indexColor = index == 0
        ? theme.colorScheme.primary
        : (index == 1
              ? const Color(0xFFC97E62)
              : theme.colorScheme.onSurfaceVariant.withValues(alpha: .55));
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            child: Text(
              '${index + 1}',
              style: TextStyle(
                color: indexColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                height: 1.25,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewSkeleton extends StatelessWidget {
  const _PreviewSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest
        .withValues(alpha: .85);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < 3; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: FractionallySizedBox(
              widthFactor: index == 2 ? .68 : .92,
              child: Container(
                height: 9,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
