import 'package:material_ui/material_ui.dart';

/// Primary play button shared by full-screen playlist detail headers.
class PlaylistPlayAllButton extends StatelessWidget {
  const PlaylistPlayAllButton({super.key, required this.onPressed, this.count});

  final VoidCallback? onPressed;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final label = (count ?? 0) > 0 ? '播放全部（$count）' : '播放全部';
    return SizedBox(
      height: 46,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF152530),
          disabledBackgroundColor: Colors.white.withValues(alpha: .35),
          disabledForegroundColor: Colors.white.withValues(alpha: .65),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18),
        ),
        icon: const Icon(Icons.play_arrow_rounded, size: 24),
        label: Text(
          label,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// Circular secondary action shared by full-screen playlist detail headers.
class PlaylistHeaderAction extends StatelessWidget {
  const PlaylistHeaderAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.showLabel = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 54,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 21,
                      color: Colors.white.withValues(
                        alpha: onTap == null ? .34 : .94,
                      ),
                    ),
                  ),
                  if (showLabel) ...[
                    const SizedBox(height: 3),
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha: onTap == null ? .38 : .76,
                        ),
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
