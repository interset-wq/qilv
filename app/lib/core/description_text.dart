/// Cleans provider-supplied playlist/album descriptions for display.
///
/// Some providers return descriptions with JSON-escaped unicode sequences,
/// HTML `<br>` tags, or encoded HTML entities. This decodes common escapes,
/// converts break/block tags to line breaks, strips remaining markup, and
/// normalizes whitespace while preserving readable paragraphs.
String cleanProviderDescription(String input) {
  var text = input;
  if (text.trim().isEmpty) return '';

  for (var pass = 0; pass < 3; pass++) {
    final before = text;
    text = text.replaceAllMapped(
      RegExp(r'\\u([0-9a-fA-F]{4})'),
      (match) => String.fromCharCode(int.parse(match.group(1)!, radix: 16)),
    );
    text = text
        .replaceAll(r'\r\n', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\r', '\r')
        .replaceAll(r'\t', ' ');
    if (text == before) break;
  }

  final breakTag = RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false);
  final blockEndTag = RegExp(
    r'<\s*/\s*(?:p|div|li|tr)\s*>',
    caseSensitive: false,
  );
  final anyTag = RegExp(r'<[^>]*>');
  for (var pass = 0; pass < 2; pass++) {
    text = text
        .replaceAll(breakTag, '\n')
        .replaceAll(blockEndTag, '\n')
        .replaceAll(anyTag, '');
    text = _decodeHtmlEntities(text);
  }

  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight())
      .toList();
  return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

String _decodeHtmlEntities(String text) {
  var result = text.replaceAllMapped(RegExp(r'&#(x?[0-9a-fA-F]+);'), (match) {
    final raw = match.group(1)!;
    final radix = raw.toLowerCase().startsWith('x') ? 16 : 10;
    final digits = radix == 16 ? raw.substring(1) : raw;
    final code = int.tryParse(digits, radix: radix);
    if (code == null || code <= 0 || code > 0x10ffff) return match.group(0)!;
    return String.fromCharCode(code);
  });
  const named = {
    '&nbsp;': ' ',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&apos;': "'",
    '&#39;': "'",
    '&amp;': '&',
  };
  for (var pass = 0; pass < 3; pass++) {
    final before = result;
    for (final entry in named.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    if (result == before) break;
  }
  return result;
}
