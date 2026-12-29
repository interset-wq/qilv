/// Shared helpers for cleaning local track metadata before display or search.
final _trailingSiteTag = RegExp(
  r'''\s*[\[\(（【]\s*(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[^\s\]\)）】]*)?\s*[\]\)）】]\s*$''',
  caseSensitive: false,
);

const _placeholderMetadata = <String>{
  '',
  '<unknown>',
  '[unknown]',
  'unknown',
  'unknown artist',
  'unknown album',
  'unknown title',
  '未知',
  '未知歌手',
  '未知艺术家',
  '未知专辑',
  'localmusic',
  'null',
  '(null)',
  'none',
};

/// Strips trailing provider/site suffixes and common placeholder values from a
/// local metadata field.
String cleanMetadataValue(String value) {
  var cleaned = value.trim();
  while (true) {
    final next = cleaned.replaceFirst(_trailingSiteTag, '').trim();
    if (next == cleaned) break;
    cleaned = next;
  }
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  return _placeholderMetadata.contains(cleaned.toLowerCase()) ? '' : cleaned;
}

/// Builds a concise online lookup query for matching a local track.
String metadataSearchQuery({required String title, required String artist}) {
  final cleanTitle = cleanMetadataValue(title);
  final cleanArtist = cleanMetadataValue(artist);
  if (cleanTitle.isEmpty) return cleanArtist;
  if (cleanArtist.isEmpty ||
      cleanTitle.toLowerCase().contains(cleanArtist.toLowerCase())) {
    return cleanTitle;
  }
  return '$cleanTitle $cleanArtist';
}
