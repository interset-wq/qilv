import 'package:material_ui/material_ui.dart';

import '../../theme/qilv_art.dart';

/// Welcome copy shown above the library feature strip on tablet/desktop.
class LibraryWelcome extends StatelessWidget {
  const LibraryWelcome({
    super.key,
    required this.subtitle,
    this.scanning = false,
  });

  final String subtitle;
  final bool scanning;

  static const _weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weekday = _weekdays[DateTime.now().weekday - 1];
    final heading = theme.textTheme.headlineSmall?.copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.4,
      height: 1.22,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$weekday，留一点时间给自己',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.primary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: .2,
          ),
        ),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '你的音乐，', style: heading),
              TextSpan(
                text: '已经安顿好。',
                style: heading?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Semantics(
          liveRegion: scanning,
          child: Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

/// Hero card with vinyl groove art and a primary play/add action.
class LibraryFeatureStrip extends StatelessWidget {
  const LibraryFeatureStrip({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.stats,
    required this.actionLabel,
    required this.actionIcon,
    required this.onAction,
  });

  final String eyebrow;
  final String title;
  final String description;
  final List<(String value, String label)> stats;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final gradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: dark
          ? const [Color(0xFF172533), Color(0xFF1A2F2D), Color(0xFF1C3531)]
          : const [Colors.white, Color(0xFFF5FAF8), Color(0xFFEEF7F4)],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final artSize = (constraints.maxWidth * .3).clamp(112.0, 224.0);
        final compact = constraints.maxWidth < 520;
        final copy = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.secondary,
                    boxShadow: [
                      BoxShadow(
                        color: theme.colorScheme.secondary.withValues(
                          alpha: .22,
                        ),
                        blurRadius: 0,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    eyebrow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                letterSpacing: -.6,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                for (var i = 0; i < stats.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      height: 22,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: theme.dividerColor,
                    ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: stats[i].$1,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        TextSpan(
                          text: ' ${stats[i].$2}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAction,
              icon: Icon(actionIcon, size: 16),
              label: Text(actionLabel),
            ),
          ],
        );
        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: theme.dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                right: artSize * .08,
                top: 0,
                bottom: 0,
                child: Center(child: GrooveArt(size: artSize)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 20 : 30,
                  compact ? 22 : 27,
                  compact ? artSize * .78 : artSize + 26,
                  compact ? 22 : 27,
                ),
                child: copy,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Three bordered stat tiles summarizing the local library.
class LibraryStatsRow extends StatelessWidget {
  const LibraryStatsRow({
    super.key,
    required this.trackCount,
    required this.favoriteCount,
    required this.playlistCount,
  });

  final int trackCount;
  final int favoriteCount;
  final int playlistCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.music_note_rounded,
            label: '全部曲目',
            value: '$trackCount 首',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: Icons.favorite_rounded,
            label: '我的收藏',
            value: '$favoriteCount 首',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: Icons.disc_full_rounded,
            label: '已整理歌单',
            value: '$playlistCount 个',
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: .78),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(alpha: .7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
