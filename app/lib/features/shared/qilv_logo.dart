import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

/// Animated QILV mark backed by a bundled Lottie vector animation, with the
/// static app icon as a graceful fallback.
class QilvAnimatedLogo extends StatelessWidget {
  const QilvAnimatedLogo({
    super.key,
    this.size = 82,
    this.animate = true,
    this.repeat = false,
  });

  final double size;
  final bool animate;
  final bool repeat;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 112 / 512);
    final fallback = ClipRRect(
      borderRadius: radius,
      child: Image.asset(
        'assets/brand/qilv-icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: '栖律应用图标',
      ),
    );
    return Semantics(
      label: '栖律标志',
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: ClipRRect(
            borderRadius: radius,
            child: Lottie.asset(
              'assets/brand/qilv-logo-lottie.json',
              width: size,
              height: size,
              fit: BoxFit.contain,
              animate: animate,
              repeat: repeat,
              errorBuilder: (_, _, _) => fallback,
            ),
          ),
        ),
      ),
    );
  }
}
