import 'dart:convert';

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

final _cjkText = RegExp(r'[\u3400-\u9fff\u3040-\u30ff\uac00-\ud7af]');
final _leadingTrackNumber = RegExp(
  r'^\s*(?:\[\d{1,3}\]|\(\d{1,3}\)|\d{1,3})[\s._\-–—]+\s*',
);
final _spacedSeparator = RegExp(r'\s+[-–—－~～]\s+');
final _compactSeparator = RegExp(r'[-–—－]');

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

/// One title/artist interpretation parsed from a local audio filename.
class FilenameMetadataCandidate {
  const FilenameMetadataCandidate({
    required this.title,
    required this.artist,
    required this.artistFirst,
  });

  final String title;
  final String artist;
  final bool artistFirst;
}

/// Decodes URI-encoded filename segments without requiring every literal
/// character to already be percent-encoded (as Android document IDs mix both).
String decodeFilenameComponent(String value) {
  if (!value.contains('%')) return value;
  final bytes = <int>[];
  final runes = value.runes.toList();
  for (var i = 0; i < runes.length; i++) {
    final rune = runes[i];
    if (rune == 0x25 && i + 2 < runes.length) {
      final first = runes[i + 1];
      final second = runes[i + 2];
      if (first < 0x80 && second < 0x80) {
        final decoded = int.tryParse(
          String.fromCharCodes([first, second]),
          radix: 16,
        );
        if (decoded != null) {
          bytes.add(decoded);
          i += 2;
          continue;
        }
      }
    }
    bytes.addAll(utf8.encode(String.fromCharCode(rune)));
  }
  return utf8.decode(bytes, allowMalformed: true);
}

/// Returns the cleaned base name of a local audio filename without extension,
/// site suffix, or a leading track number.
String metadataFilenameStem(String filename) {
  var name = filename.trim().replaceAll('\\', '/');
  final slash = name.lastIndexOf('/');
  if (slash >= 0) name = name.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  name = decodeFilenameComponent(name);
  if (name.contains('/')) name = name.split('/').last;
  var cleaned = cleanMetadataValue(name);
  cleaned = cleanMetadataValue(cleaned.replaceFirst(_leadingTrackNumber, ''));
  return cleaned;
}

/// Builds both naming-order candidates from a local filename. Downloaded
/// libraries frequently use either `Artist - Title` or `Title - Artist`, so
/// the calibration dialog lets the user pick the right interpretation.
List<FilenameMetadataCandidate> filenameMetadataCandidates(String filename) {
  final stem = metadataFilenameStem(filename);
  if (stem.isEmpty) return const [];
  Match? match = _spacedSeparator.firstMatch(stem);
  if (match == null) {
    final hasContext = _cjkText.hasMatch(stem) || stem.contains(RegExp(r'\s'));
    if (hasContext) match = _compactSeparator.firstMatch(stem);
  }
  if (match == null) return const [];
  final left = cleanMetadataValue(stem.substring(0, match.start));
  final right = cleanMetadataValue(stem.substring(match.end));
  if (left.isEmpty || right.isEmpty) return const [];
  final candidates = [
    FilenameMetadataCandidate(title: right, artist: left, artistFirst: true),
  ];
  if (left.toLowerCase() != right.toLowerCase()) {
    candidates.add(
      FilenameMetadataCandidate(title: left, artist: right, artistFirst: false),
    );
  }
  return candidates;
}
