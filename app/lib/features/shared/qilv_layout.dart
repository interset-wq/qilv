import 'package:material_ui/material_ui.dart';

import 'source_logo.dart';

import 'mobile_ui.dart';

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

/// Unified page title used by every top-level page header.
class QilvPageTitle extends StatelessWidget {
  const QilvPageTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 620;
    return Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontSize: compact ? 24 : 28,
          fontWeight: FontWeight.w800,
          letterSpacing: compact ? -.5 : -.8,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Standard page header with a unified title and optional trailing actions.
class QilvPageHeader extends StatelessWidget {
  const QilvPageHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 620;
        final titleWidget = QilvPageTitle(title);
        if (trailing == null) return titleWidget;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [titleWidget, const SizedBox(height: 12), trailing!],
          );
        }
        return Row(
          children: [
            Expanded(child: titleWidget),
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
    this.sourceId = '',
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;
  final String sourceId;

  @override
  Widget build(BuildContext context) {
    return QilvMobilePill(
      label: label,
      selected: selected,
      onTap: onTap,
      leading: QilvSourceLogo(
        source: sourceId.isNotEmpty ? sourceId : label,
        size: compact ? 17 : 18,
      ),
    );
  }
}
