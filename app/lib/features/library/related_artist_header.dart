import 'package:material_ui/material_ui.dart';

import '../../theme/qilv_art.dart';

class RelatedArtistHeader extends StatelessWidget {
  const RelatedArtistHeader({
    super.key,
    required this.name,
    required this.enabled,
    required this.onPlay,
    required this.onShuffle,
  });

  final String name;
  final bool enabled;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.colorScheme.primary.withValues(alpha: .10),
                    theme.colorScheme.surface,
                    theme.colorScheme.primary.withValues(alpha: .045),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -98,
            right: -46,
            child: _Orbit(size: 220, color: theme.colorScheme.primary),
          ),
          Positioned(
            bottom: -132,
            left: -88,
            child: _Orbit(size: 180, color: theme.colorScheme.primary),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    QilvArtistAvatar(
                      name: name,
                      size: 78,
                      borderRadius: BorderRadius.circular(26),
                      shadowColor: theme.colorScheme.primary.withValues(
                        alpha: .20,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontSize: 27,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: FilledButton.icon(
                          onPressed: enabled ? onPlay : null,
                          icon: const Icon(Icons.play_arrow_rounded, size: 22),
                          label: const Text('播放全部'),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton.icon(
                          onPressed: enabled ? onShuffle : null,
                          icon: const Icon(Icons.shuffle_rounded, size: 17),
                          label: const Text('随机播放'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.colorScheme.onSurface,
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Orbit extends StatelessWidget {
  const _Orbit({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color.withValues(alpha: .09)),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .025),
          spreadRadius: 24,
          blurRadius: 0,
        ),
        BoxShadow(
          color: color.withValues(alpha: .02),
          spreadRadius: 48,
          blurRadius: 0,
        ),
      ],
    ),
  );
}
