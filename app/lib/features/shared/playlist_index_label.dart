import 'package:material_ui/material_ui.dart';

/// Fixed-width playlist sequence number that never wraps onto a second line.
/// Long numbers (3+ digits) shrink inside the slot instead of breaking.
class PlaylistIndexLabel extends StatelessWidget {
  const PlaylistIndexLabel({
    super.key,
    required this.value,
    required this.style,
    this.width = 36,
    this.pad = false,
    this.alignment = Alignment.center,
  });

  final int value;
  final TextStyle? style;
  final double width;
  final bool pad;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final label = pad ? value.toString().padLeft(2, '0') : '$value';
    final effectiveStyle = (style ?? Theme.of(context).textTheme.labelSmall)
        ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return SizedBox(
      width: width,
      child: Align(
        alignment: alignment,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: effectiveStyle,
          ),
        ),
      ),
    );
  }
}
