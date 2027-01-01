/// Splits provider artist strings into individual clickable artist names.
///
/// Providers use different multi-artist delimiters (`/`, `、`, `&`, `,`,
/// `feat.`, `ft.`, `with`, `x`, ...); parentheses around featured credits are
/// normalized before splitting.
List<String> splitArtistNames(String raw) {
  final normalized = raw
      .replaceAll(RegExp(r'[\(\)（）\[\]【】]'), ' ')
      .replaceAll('，', ',')
      .replaceAll('；', ';')
      .replaceAll('／', '/')
      .replaceAll('＆', '&')
      .replaceAll('｜', '|');
  final parts = normalized.split(
    RegExp(
      r'(?:\s*(?:[/、,;|&×])\s*)|(?:\s+(?:feat\.?|ft\.?|featuring|with|vs\.?|x)\s+)',
      caseSensitive: false,
    ),
  );
  final names = <String>[];
  final seen = <String>{};
  for (final part in parts) {
    final name = part
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s\-–—:：]+'), '')
        .replaceAll(RegExp(r'[\s\-–—:：]+$'), '');
    if (name.isEmpty) continue;
    final lower = name.toLowerCase();
    if (lower == 'feat' ||
        lower == 'ft' ||
        lower == 'featuring' ||
        lower == 'with' ||
        lower == 'vs' ||
        lower == 'vs.' ||
        lower == 'x') {
      continue;
    }
    if (seen.add(lower)) names.add(name);
  }
  return names;
}
