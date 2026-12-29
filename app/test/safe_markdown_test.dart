import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/assistant/safe_markdown.dart';

void main() {
  test('markdown renderer treats HTML as literal text and styles emphasis', () {
    final theme = ThemeData();
    final spans = buildMarkdownSpans(
      '# Title\n**bold** and *italic* with `code`\n'
      '<script>alert(1)</script>\n'
      '[link](javascript:alert(1))',
      const TextStyle(fontSize: 14),
      theme,
    );
    final plain = spans
        .map((span) => span is TextSpan ? span.toPlainText() : '')
        .join();
    expect(plain, contains('<script>alert(1)</script>'));
    expect(plain, contains('bold'));
    expect(plain, contains('[link](javascript:alert(1))'));

    final bold = spans
        .whereType<TextSpan>()
        .where((span) => span.style?.fontWeight == FontWeight.w700)
        .map((span) => span.toPlainText());
    expect(bold.any((text) => text.contains('bold')), isTrue);
    final italic = spans
        .whereType<TextSpan>()
        .where((span) => span.style?.fontStyle == FontStyle.italic)
        .map((span) => span.toPlainText());
    expect(italic.any((text) => text.contains('italic')), isTrue);
    final code = spans
        .whereType<TextSpan>()
        .where((span) => span.style?.fontFamily == 'monospace')
        .map((span) => span.toPlainText());
    expect(code.any((text) => text.contains('code')), isTrue);
  });

  test('assistant events parse tool, confirm, and error payloads', () {
    final tool = AssistantEvent.fromJson({
      'type': 'tool',
      'tool': 'library_search',
      'status': 'running',
    });
    expect(tool.type, 'tool');
    expect(tool.tool, 'library_search');
    expect(tool.status, 'running');

    final confirm = AssistantConfirmation.fromJson({
      'id': 'abc',
      'tool': 'favorite_set',
      'arguments': '{"query":"Song"}',
      'summary': 'Set favorite',
    });
    expect(confirm.id, 'abc');
    expect(confirm.tool, 'favorite_set');
    expect(confirm.summary, 'Set favorite');

    final legacyDelta = AssistantEvent.fromJson({'delta': 'hi'});
    expect(legacyDelta.type, 'delta');
    expect(legacyDelta.delta, 'hi');

    final error = AssistantEvent.fromJson({
      'type': 'error',
      'error': 'provider unavailable',
    });
    expect(error.error, 'provider unavailable');
  });
}
