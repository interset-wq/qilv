import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Shared mobile-first building blocks. These favor the compact hierarchies,
/// pill controls, borderless surfaces, and larger artwork used by native
/// music apps instead of the desktop web-style card layout.
class QilvMobileCard extends StatelessWidget {
  const QilvMobileCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 22,
    this.color,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final decoration = BoxDecoration(
      color: gradient == null ? (color ?? theme.colorScheme.surface) : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: dark || gradient != null
          ? null
          : [
              BoxShadow(
                color: const Color(0xFF172333).withValues(alpha: .055),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
    );
    final content = Padding(padding: padding, child: child);
    if (onTap == null) {
      return Container(margin: margin, decoration: decoration, child: content);
    }
    return Padding(
      padding: margin,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: decoration,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onTap,
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Section title sized for phones, with an optional compact action.
class QilvMobileSectionTitle extends StatelessWidget {
  const QilvMobileSectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.actionIcon = Icons.chevron_right_rounded,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton.icon(
            onPressed: onAction,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
            iconAlignment: IconAlignment.end,
            icon: Icon(actionIcon, size: 17),
            label: Text(actionLabel!, style: const TextStyle(fontSize: 12.5)),
          ),
      ],
    );
  }
}

/// Circular icon action with a soft tonal fill; avoids outlined web buttons.
class QilvMobileIconButton extends StatelessWidget {
  const QilvMobileIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
    this.size = 42,
    this.iconSize = 20,
    this.color,
    this.foreground,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool filled;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg =
        color ??
        (filled
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHigh);
    final fg =
        foreground ??
        (filled ? theme.colorScheme.primary : theme.colorScheme.onSurface);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              icon,
              size: iconSize,
              color: onPressed == null ? theme.disabledColor : fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill filter/chip used for sources, categories, and search scopes.
class QilvMobilePill extends StatelessWidget {
  const QilvMobilePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.leading,
    this.trailing,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final selectedBg = dark
        ? theme.colorScheme.primaryContainer
        : Color.alphaBlend(
            theme.colorScheme.primary.withValues(alpha: .15),
            theme.colorScheme.surface,
          );
    final fg = selected
        ? (dark
              ? theme.colorScheme.onPrimaryContainer
              : theme.colorScheme.primary)
        : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: selected ? selectedBg : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (leading != null) ...[
                      IconTheme(
                        data: IconThemeData(color: fg),
                        child: leading!,
                      ),
                      const SizedBox(width: 6),
                    ] else if (icon != null) ...[
                      Icon(icon, size: 16, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                        color: fg,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 4),
                      trailing!,
                    ],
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

/// Segmented capsule control (search scope, collection mode, etc.).
class QilvMobileSegmented extends StatelessWidget {
  const QilvMobileSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selectedIndex,
                label: labels[i],
                child: ExcludeSemantics(
                  child: Material(
                    color: i == selectedIndex
                        ? theme.colorScheme.surface
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    elevation: i == selectedIndex ? 1 : 0,
                    shadowColor: Colors.black.withValues(alpha: .16),
                    child: InkWell(
                      onTap: () => onChanged(i),
                      child: SizedBox(
                        height: 36,
                        child: Center(
                          child: Text(
                            labels[i],
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 13,
                              fontWeight: i == selectedIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == selectedIndex
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pill-shaped search input decoration with no outline.
InputDecoration qilvMobileSearchDecoration(
  BuildContext context, {
  required String hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final theme = Theme.of(context);
  return InputDecoration(
    hintText: hintText,
    filled: true,
    fillColor: theme.colorScheme.surface,
    prefixIcon: prefixIcon ?? const Icon(Icons.search_rounded, size: 21),
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    hintStyle: theme.textTheme.bodyMedium?.copyWith(
      fontSize: 13.5,
      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .8),
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(26),
      borderSide: BorderSide(
        color: theme.colorScheme.secondary.withValues(alpha: .5),
        width: 1.2,
      ),
    ),
  );
}

/// Full-width primary action pill used on phone detail headers.
class QilvMobilePrimaryButton extends StatelessWidget {
  const QilvMobilePrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.expanded = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: Size(expanded ? double.infinity : 0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
    );
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Underline tab bar with a sliding, stretching indicator for top navigation.
class QilvElasticTabs extends StatefulWidget {
  const QilvElasticTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.expand = true,
    this.height = 44,
    this.fontSize = 14,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool expand;
  final double height;
  final double fontSize;

  @override
  State<QilvElasticTabs> createState() => _QilvElasticTabsState();
}

class _QilvElasticTabsState extends State<QilvElasticTabs>
    with SingleTickerProviderStateMixin {
  final _stackKey = GlobalKey();
  final _scroll = ScrollController();
  List<GlobalKey> _tabKeys = const [];
  late final AnimationController _controller;
  double _fromLeft = 0;
  double _toLeft = 0;
  double _fromWidth = 0;
  double _toWidth = 0;
  double _stackWidth = 0;
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    _tabKeys = List.generate(widget.labels.length, (_) => GlobalKey());
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 430),
    );
    _scheduleMeasure(animate: false);
  }

  @override
  void didUpdateWidget(covariant QilvElasticTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.labels.length != _tabKeys.length) {
      _tabKeys = List.generate(widget.labels.length, (_) => GlobalKey());
      _scheduleMeasure(animate: false);
      return;
    }
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      final currentLeft = _visualLeft;
      final currentWidth = _visualWidth;
      _fromLeft = currentLeft;
      _fromWidth = currentWidth;
      _toLeft = currentLeft;
      _toWidth = currentWidth;
      _scheduleMeasure(animate: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  double get _visualLeft {
    if (!_measured) return 0;
    final t = Curves.easeOutBack.transform(_controller.value.clamp(0.0, 1.0));
    return lerpDouble(_fromLeft, _toLeft, t) ?? _toLeft;
  }

  double get _visualWidth {
    if (!_measured) return 0;
    final t = Curves.easeInOutCubic.transform(
      _controller.value.clamp(0.0, 1.0),
    );
    final base = lerpDouble(_fromWidth, _toWidth, t) ?? _toWidth;
    final stretch = 1 + math.sin(math.pi * t).abs() * 0.8;
    return base * stretch;
  }

  void _scheduleMeasure({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final index = widget.selectedIndex.clamp(0, widget.labels.length - 1);
      final stackBox =
          _stackKey.currentContext?.findRenderObject() as RenderBox?;
      final tabBox =
          _tabKeys[index].currentContext?.findRenderObject() as RenderBox?;
      if (stackBox == null || tabBox == null || !stackBox.hasSize) return;
      final offset = tabBox.localToGlobal(Offset.zero, ancestor: stackBox);
      final tabWidth = tabBox.size.width;
      final barWidth = (tabWidth * 0.56).clamp(20.0, 44.0).toDouble();
      final targetLeft = offset.dx + (tabWidth - barWidth) / 2;
      final stackWidth = stackBox.size.width;
      if (!animate || !_measured) {
        setState(() {
          _stackWidth = stackWidth;
          _fromLeft = targetLeft;
          _toLeft = targetLeft;
          _fromWidth = barWidth;
          _toWidth = barWidth;
          _measured = true;
          _controller.value = 1;
        });
      } else {
        _stackWidth = stackWidth;
        _toLeft = targetLeft;
        _toWidth = barWidth;
        _controller.forward(from: 0);
      }
      if (!widget.expand && _scroll.hasClients) {
        final tabContext = _tabKeys[index].currentContext;
        if (tabContext != null) {
          Scrollable.ensureVisible(
            tabContext,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: .5,
          );
        }
      }
    });
  }

  Widget _indicator(ThemeData theme) {
    if (!_measured) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOutCubic.transform(
          _controller.value.clamp(0.0, 1.0),
        );
        final base = lerpDouble(_fromWidth, _toWidth, t) ?? _toWidth;
        final visualWidth = base * (1 + math.sin(math.pi * t).abs() * 0.8);
        final rawLeft =
            lerpDouble(
              _fromLeft,
              _toLeft,
              Curves.easeOutBack.transform(_controller.value.clamp(0.0, 1.0)),
            ) ??
            _toLeft;
        final visualLeft = rawLeft
            .clamp(0.0, math.max(0.0, _stackWidth - visualWidth))
            .toDouble();
        return Positioned(
          left: visualLeft,
          bottom: 0,
          width: visualWidth,
          height: 3,
          child: child!,
        );
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          gradient: LinearGradient(
            colors: [theme.colorScheme.primary, theme.colorScheme.secondary],
          ),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.primary.withValues(alpha: .32),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int index) {
    final theme = Theme.of(context);
    final active = index == widget.selectedIndex;
    final label = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.expand ? 6 : 14,
        vertical: 10,
      ),
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 180),
        style: theme.textTheme.bodyMedium!.copyWith(
          fontSize: widget.fontSize,
          fontWeight: active ? FontWeight.w800 : FontWeight.w500,
          color: active
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
        child: Text(
          widget.labels[index],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    final child = Semantics(
      button: true,
      selected: active,
      label: widget.labels[index],
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => widget.onSelected(index),
            child: widget.expand ? Center(child: label) : label,
          ),
        ),
      ),
    );
    return KeyedSubtree(
      key: _tabKeys[index],
      child: widget.expand ? Expanded(child: child) : child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.labels.isEmpty) return const SizedBox.shrink();
    final row = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.labels.length; i++) _tab(context, i),
      ],
    );
    if (widget.expand) {
      return SizedBox(
        height: widget.height,
        child: Stack(
          key: _stackKey,
          clipBehavior: Clip.none,
          children: [row, _indicator(theme)],
        ),
      );
    }
    return SizedBox(
      height: widget.height,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: Stack(
          key: _stackKey,
          clipBehavior: Clip.none,
          children: [row, _indicator(theme)],
        ),
      ),
    );
  }
}

/// Taobao-style rounded search bar with an embedded brand search button.
///
/// When [readOnly] is true the box behaves like a tappable entry point that
/// opens a dedicated search page instead of accepting inline typing.
class QilvTaobaoSearchBox extends StatelessWidget {
  const QilvTaobaoSearchBox({
    super.key,
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.searching = false,
    this.searchLabel = '搜索',
    this.readOnly = false,
    this.onTap,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool searching;
  final String searchLabel;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool autofocus;

  void _submit() {
    if (readOnly) {
      onTap?.call();
      return;
    }
    onSubmitted?.call(controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final hintStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 13.5,
      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .78),
    );
    final box = Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: dark ? .22 : .10),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF172333).withValues(alpha: .07),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 22,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: readOnly
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Text(
                      hintText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: hintStyle,
                    ),
                  )
                : TextField(
                    controller: controller,
                    autofocus: autofocus,
                    textInputAction: TextInputAction.search,
                    onChanged: onChanged,
                    onSubmitted: (_) => _submit(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      height: 1.25,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      hintText: hintText,
                      hintMaxLines: 1,
                      hintStyle: hintStyle,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
          ),
          if (!readOnly)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return IconButton(
                  tooltip: '清空搜索',
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  icon: Icon(
                    Icons.cancel_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: .65,
                    ),
                  ),
                );
              },
            ),
          const SizedBox(width: 3),
          Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.colorScheme.primary,
                    theme.colorScheme.secondary,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: .26),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: searching ? null : (readOnly ? null : _submit),
                child: SizedBox(
                  height: 38,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    child: Center(
                      child: searching
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              searchLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (!readOnly) return box;
    return Semantics(
      button: true,
      label: hintText,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: onTap,
            child: box,
          ),
        ),
      ),
    );
  }
}
