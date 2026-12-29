import 'package:material_ui/material_ui.dart';

/// Bordered surface matching the quiet white cards in the design language.
class QilvPanel extends StatelessWidget {
  const QilvPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.radius = 16,
    this.color,
    this.gradient,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? theme.cardTheme.color) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? theme.dividerColor),
      ),
      child: child,
    );
  }
}

/// Standard page header: eyebrow, title, description, and optional trailing
/// actions. Stacks into a column on narrow phone layouts.
class QilvPageHeader extends StatelessWidget {
  const QilvPageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 620;
        final copy = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (eyebrow != null) ...[
              Text(
                eyebrow!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .2,
                ),
              ),
              SizedBox(height: narrow ? 6 : 9),
            ],
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontSize: narrow ? 25 : 30,
                fontWeight: FontWeight.w700,
                letterSpacing: narrow ? -.75 : -1.1,
                height: 1.2,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: narrow ? 12 : 13,
                    height: 1.65,
                  ),
                ),
              ),
            ],
          ],
        );
        if (trailing == null) return copy;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [copy, const SizedBox(height: 12), trailing!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: copy),
            const SizedBox(width: 20),
            trailing!,
          ],
        );
      },
    );
  }
}

/// Section heading with a title and optional right-side meta or action.
class QilvSectionHeading extends StatelessWidget {
  const QilvSectionHeading({
    super.key,
    required this.title,
    this.meta,
    this.trailing,
  });

  final String title;
  final String? meta;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (meta != null)
          Text(meta!, style: theme.textTheme.bodySmall?.copyWith(fontSize: 11)),
        ?trailing,
      ],
    );
  }
}

/// Small jade-wash notice/callout used for safety notes and source context.
class QilvNoteCard extends StatelessWidget {
  const QilvNoteCard({
    super.key,
    required this.child,
    this.icon,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final IconData? icon;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 9),
          ],
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Pill toggle used for source selection in Discover.
class QilvSourcePill extends StatelessWidget {
  const QilvSourcePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedBg = theme.colorScheme.primaryContainer;
    final selectedInk = theme.colorScheme.onPrimaryContainer;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: selected ? selectedBg : theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: BorderSide(
              color: selected
                  ? theme.colorScheme.secondary.withValues(alpha: .45)
                  : theme.dividerColor,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(9),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 40 : 31),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 11 : 10,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? theme.colorScheme.secondary
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: .55,
                              ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: compact ? 12 : 11,
                        color: selected
                            ? selectedInk
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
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
