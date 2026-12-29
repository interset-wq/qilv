import 'package:material_ui/material_ui.dart';

/// A conservative Markdown renderer for assistant answers. It never executes
/// HTML or opens links; only inline emphasis, code, headings, and bullet lists
/// are rendered as native text spans.
class SafeMarkdown extends StatelessWidget {
  const SafeMarkdown({super.key, required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base =
        style ?? TextStyle(height: 1.55, color: theme.colorScheme.onSurface);
    return SelectableText.rich(
      TextSpan(style: base, children: buildMarkdownSpans(text, base, theme)),
    );
  }
}

List<InlineSpan> buildMarkdownSpans(
  String text,
  TextStyle base,
  ThemeData theme,
) {
  final spans = <InlineSpan>[];
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  var inCodeBlock = false;
  final codeLines = <String>[];

  void addCodeBlock() {
    if (codeLines.isEmpty) return;
    spans.add(
      TextSpan(
        text: '${codeLines.join('\n')}\n',
        style: base.copyWith(
          fontFamily: 'monospace',
          fontSize: (base.fontSize ?? 14) - 1,
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        ),
      ),
    );
    codeLines.clear();
  }

  for (final rawLine in lines.take(400)) {
    final line = rawLine.trimRight();
    if (line.trimLeft().startsWith('```')) {
      if (inCodeBlock) {
        addCodeBlock();
        inCodeBlock = false;
      } else {
        inCodeBlock = true;
      }
      continue;
    }
    if (inCodeBlock) {
      codeLines.add(line);
      continue;
    }
    if (line.trim().isEmpty) {
      spans.add(TextSpan(text: '\n', style: base));
      continue;
    }
    var content = line;
    var lineStyle = base;
    final heading = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(content);
    if (heading != null) {
      content = heading.group(2) ?? '';
      final level = heading.group(1)?.length ?? 1;
      lineStyle = base.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: (base.fontSize ?? 14) + (level <= 2 ? 3 : 1),
      );
    } else if (RegExp(r'^\s*[-*+]\s+').hasMatch(content)) {
      content = content.replaceFirst(RegExp(r'^\s*[-*+]\s+'), '• ');
    }
    spans.addAll(buildInlineSpans(content, lineStyle, theme));
    spans.add(TextSpan(text: '\n', style: base));
  }
  if (inCodeBlock) addCodeBlock();
  return spans;
}

List<InlineSpan> buildInlineSpans(
  String text,
  TextStyle style,
  ThemeData theme,
) {
  final spans = <InlineSpan>[];
  final buffer = StringBuffer();

  void flush() {
    if (buffer.isEmpty) return;
    spans.add(TextSpan(text: buffer.toString(), style: style));
    buffer.clear();
  }

  var index = 0;
  while (index < text.length) {
    final remaining = text.substring(index);
    if (remaining.startsWith('**')) {
      final end = text.indexOf('**', index + 2);
      if (end > index + 2) {
        flush();
        spans.addAll(
          buildInlineSpans(
            text.substring(index + 2, end),
            style.copyWith(fontWeight: FontWeight.w700),
            theme,
          ),
        );
        index = end + 2;
        continue;
      }
    }
    if (remaining.startsWith('`')) {
      final end = text.indexOf('`', index + 1);
      if (end > index + 1) {
        flush();
        spans.add(
          TextSpan(
            text: text.substring(index + 1, end),
            style: style.copyWith(
              fontFamily: 'monospace',
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        );
        index = end + 1;
        continue;
      }
    }
    if (remaining.startsWith('~~')) {
      final end = text.indexOf('~~', index + 2);
      if (end > index + 2) {
        flush();
        spans.add(
          TextSpan(
            text: text.substring(index + 2, end),
            style: style.copyWith(decoration: TextDecoration.lineThrough),
          ),
        );
        index = end + 2;
        continue;
      }
    }
    if (remaining.startsWith('*') && !remaining.startsWith('**')) {
      final end = text.indexOf('*', index + 1);
      if (end > index + 1) {
        flush();
        spans.add(
          TextSpan(
            text: text.substring(index + 1, end),
            style: style.copyWith(fontStyle: FontStyle.italic),
          ),
        );
        index = end + 1;
        continue;
      }
    }
    if (remaining.startsWith('[')) {
      final close = text.indexOf('](', index + 1);
      final end = close == -1 ? -1 : text.indexOf(')', close + 2);
      if (close > index + 1 && end > close + 2) {
        final label = text.substring(index + 1, close);
        final url = text.substring(close + 2, end);
        if (!url.toLowerCase().startsWith('javascript:') &&
            !url.toLowerCase().startsWith('data:')) {
          flush();
          spans.add(
            TextSpan(
              text: label,
              style: style.copyWith(
                decoration: TextDecoration.underline,
                color: theme.colorScheme.primary,
              ),
            ),
          );
          spans.add(
            TextSpan(
              text: ' ($url)',
              style: style.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: (style.fontSize ?? 14) - 1,
              ),
            ),
          );
          index = end + 1;
          continue;
        }
      }
    }
    buffer.write(text[index]);
    index++;
  }
  flush();
  return spans;
}
