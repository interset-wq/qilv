import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/source_logo.dart';

/// Full-page Discover content shown while online features are still disabled.
///
/// It replaces the otherwise mostly empty recommendation/hot-song area with a
/// complete onboarding overview: what enabling unlocks, which providers are
/// available, and reassurance that local features remain usable.
class DiscoverOfflineView extends StatelessWidget {
  const DiscoverOfflineView({
    super.key,
    required this.sources,
    required this.compact,
    required this.onEnable,
    required this.onManageSources,
    required this.onOpenLibrary,
  });

  final List<MusicSource> sources;
  final bool compact;
  final VoidCallback onEnable;
  final VoidCallback onManageSources;
  final VoidCallback onOpenLibrary;

  static const _features = <_OfflineFeature>[
    _OfflineFeature(
      icon: Icons.travel_explore_rounded,
      title: '跨音源搜索',
      description: '同时搜索已启用音源，保留每条结果的来源与版本信息。',
    ),
    _OfflineFeature(
      icon: Icons.auto_awesome_motion_rounded,
      title: '推荐与分类歌单',
      description: '按音源浏览推荐歌单、分类歌单、专辑与歌单详情。',
    ),
    _OfflineFeature(
      icon: Icons.local_fire_department_outlined,
      title: '此刻热听与榜单',
      description: '查看各平台热歌与榜单，快速播放、收藏或加入队列。',
    ),
    _OfflineFeature(
      icon: Icons.link_rounded,
      title: '分享链接解析',
      description: '粘贴单曲、歌单或专辑链接，直接定位到对应内容。',
    ),
    _OfflineFeature(
      icon: Icons.lyrics_outlined,
      title: '歌词与下载',
      description: '按音源能力获取歌词、下载曲目或转换本地音频格式。',
    ),
    _OfflineFeature(
      icon: Icons.swap_horiz_rounded,
      title: '自动换源播放',
      description: '当前音源播放失败时，自动尝试其他已启用音源。',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hero(context, theme),
                const SizedBox(height: 18),
                compact
                    ? const QilvMobileSectionTitle(title: '开启后你可以')
                    : const QilvSectionHeading(title: '开启后你可以'),
                const SizedBox(height: 10),
                _featureGrid(constraints.maxWidth),
                const SizedBox(height: 20),
                _sourcesSection(context, theme),
                const SizedBox(height: 18),
                _localSection(context, theme),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _hero(BuildContext context, ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    return QilvMobileCard(
      padding: EdgeInsets.all(compact ? 18 : 22),
      radius: 24,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          theme.colorScheme.primaryContainer.withValues(alpha: dark ? .9 : .82),
          theme.colorScheme.secondaryContainer.withValues(
            alpha: dark ? .72 : .7,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: .78),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.explore_outlined,
                  size: 25,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '开启在线功能，发现更多好音乐',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: compact ? 19 : 22,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '跨音源搜索歌曲、歌单与专辑，查看各平台推荐与热歌，并解析分享链接。'
                      '在线功能默认关闭，开启前需阅读并同意使用说明。',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: compact ? 12.5 : 13.5,
                        height: 1.65,
                        color: theme.colorScheme.onPrimaryContainer.withValues(
                          alpha: .85,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onEnable,
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: const Text('查看说明并开启'),
              ),
              TextButton.icon(
                onPressed: onManageSources,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('管理音源与账号'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 14,
                color: theme.colorScheme.onPrimaryContainer.withValues(
                  alpha: .72,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '开启后可跨音源搜索、播放、查看推荐与热歌，并解析分享链接。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onPrimaryContainer.withValues(
                      alpha: .78,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _featureGrid(double maxWidth) {
    final columns = maxWidth < 600 ? 2 : 3;
    const spacing = 10.0;
    final cardWidth = (maxWidth - (columns - 1) * spacing) / columns;
    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final feature in _features)
          SizedBox(
            width: cardWidth,
            child: _FeatureCard(feature: feature),
          ),
      ],
    );
  }

  Widget _sourcesSection(BuildContext context, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '支持在线发现的音源',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: compact ? 15 : 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              sources.isEmpty ? '正在读取' : '${sources.length} 个可用',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ),
        const SizedBox(height: 9),
        if (sources.isEmpty)
          Text(
            '尚未读取到音源列表，可前往「音源与账号」刷新或检查网络连接。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.55,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final source in sources)
                QilvMobilePill(
                  label: source.name,
                  selected: false,
                  leading: QilvSourceLogo(source: source.id, size: 18),
                  onTap: onManageSources,
                ),
            ],
          ),
      ],
    );
  }

  Widget _localSection(BuildContext context, ThemeData theme) {
    return QilvNoteCard(
      icon: Icons.library_music_outlined,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '本地曲库不受影响',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '本地曲库、歌单、播放、歌词文件与工具箱无需开启在线功能即可使用。'
            '音源 Cookie 只保存在系统安全存储中；在线功能可随时关闭。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              height: 1.6,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onOpenLibrary,
            icon: const Icon(Icons.library_music_rounded, size: 16),
            label: const Text('前往本地曲库'),
          ),
        ],
      ),
    );
  }
}

class _OfflineFeature {
  const _OfflineFeature({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.feature});

  final _OfflineFeature feature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: .72,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              feature.icon,
              size: 18,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            feature.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            feature.description,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              height: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
