import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/description_text.dart';

void main() {
  test('cleans escaped provider descriptions and HTML line breaks', () {
    final cleaned = cleanProviderDescription(
      r'\u0026gt;\u0026gt;\u003cbr\u003e新番原声集\u003cbr\u003e'
      r'\u003cp\u003e第二段 &amp; 说明\u003c/p\u003e',
    );
    expect(cleaned, '>>\n新番原声集\n第二段 & 说明');
  });

  test('decodes nested HTML entities and preserves plain text', () {
    expect(
      cleanProviderDescription('A&lt;br/&gt;B &amp; C &#39;quoted&#39;'),
      "A\nB & C 'quoted'",
    );
    expect(cleanProviderDescription('  普通说明  '), '普通说明');
  });
}
