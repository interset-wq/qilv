import 'package:material_ui/material_ui.dart';

/// Collapsible multi-line text with an explicit expand/collapse action.
class ExpandableDescription extends StatefulWidget {
  const ExpandableDescription({
    super.key,
    required this.text,
    required this.style,
    this.maxLines = 3,
    this.expandLabel = '展开全文',
    this.collapseLabel = '收起',
    this.expandedBackgroundColor,
    this.expandedPadding = const EdgeInsets.fromLTRB(12, 10, 12, 8),
  });

  final String text;
  final TextStyle style;
  final int maxLines;
  final String expandLabel;
  final String collapseLabel;

  /// Optional contrast scrim shown only while expanded, for descriptions over
  /// backdrops that fade into the page surface.
  final Color? expandedBackgroundColor;
  final EdgeInsetsGeometry expandedPadding;

  @override
  State<ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: widget.maxLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        final linkColor = widget.style.color ?? Colors.white;
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.text,
              maxLines: _expanded ? null : widget.maxLines,
              overflow: _expanded
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: widget.style,
            ),
            if (overflows)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  foregroundColor: linkColor.withValues(alpha: .88),
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  _expanded ? widget.collapseLabel : widget.expandLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
        if (_expanded && widget.expandedBackgroundColor != null) {
          return Container(
            padding: widget.expandedPadding,
            decoration: BoxDecoration(
              color: widget.expandedBackgroundColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: content,
          );
        }
        return content;
      },
    );
  }
}
