import 'package:material_ui/material_ui.dart';

/// Compact inline metadata link used by the persistent player bar.
class TrackMetaLink extends StatelessWidget {
  const TrackMetaLink({
    super.key,
    required this.tooltip,
    required this.text,
    required this.style,
    required this.onTap,
  });

  final String tooltip;
  final String text;
  final TextStyle? style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
