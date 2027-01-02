import 'dart:convert';

import 'models.dart';

/// Converts a remote provider result into a lazily-resolved queue track.
LocalTrack remotePlaybackTrack(RemoteTrack track, {String quality = 'auto'}) =>
    LocalTrack(
      path: '',
      title: track.name,
      artist: track.artist,
      album: track.album,
      format: track.ext,
      size: 0,
      duration: track.duration,
      favorite: false,
      cover: track.cover,
      remoteSource: track.source,
      remoteId: track.id,
      remoteQuality: quality,
      remotePayload: track.toJson(),
    );

/// Whether [current] refers to the same local or remote queue item as [track].
bool samePlaybackTrack(LocalTrack? current, LocalTrack track) {
  if (current == null || current.isRemote != track.isRemote) return false;
  return current.isRemote
      ? current.remoteSource == track.remoteSource &&
            current.remoteId == track.remoteId
      : current.path == track.path;
}

/// Whether [current] is the remote provider result [track]. When playback has
/// switched to another provider, the replaced queue item keeps the same
/// recording metadata, so fall back to matching title/artist/duration.
bool isCurrentRemoteTrack(LocalTrack? current, RemoteTrack track) {
  if (current == null || !current.isRemote) return false;
  if (current.remoteSource == track.source && current.remoteId == track.id) {
    return true;
  }
  return _sameRemoteMetadata(
    current,
    title: track.name,
    artist: track.artist,
    duration: track.duration,
  );
}

/// Finds the playlist entry representing [current], preferring an exact
/// provider id match before falling back to metadata after a source switch.
int findCurrentRemoteIndex(List<RemoteTrack> tracks, LocalTrack? current) {
  if (current == null || !current.isRemote) return -1;
  for (var i = 0; i < tracks.length; i++) {
    if (current.remoteSource == tracks[i].source &&
        current.remoteId == tracks[i].id) {
      return i;
    }
  }
  for (var i = 0; i < tracks.length; i++) {
    if (_sameRemoteMetadata(
      current,
      title: tracks[i].name,
      artist: tracks[i].artist,
      duration: tracks[i].duration,
    )) {
      return i;
    }
  }
  return -1;
}

bool _sameRemoteMetadata(
  LocalTrack current, {
  required String title,
  required String artist,
  required int duration,
}) {
  final currentTitle = _normalizeMatchText(current.title);
  final targetTitle = _normalizeMatchText(title);
  if (currentTitle.isEmpty || currentTitle != targetTitle) return false;
  final currentArtist = _normalizeMatchText(current.artist);
  final targetArtist = _normalizeMatchText(artist);
  if (currentArtist.isNotEmpty &&
      targetArtist.isNotEmpty &&
      !currentArtist.contains(targetArtist) &&
      !targetArtist.contains(currentArtist)) {
    return false;
  }
  if (current.duration > 0 &&
      duration > 0 &&
      (current.duration - duration).abs() > 15) {
    return false;
  }
  return true;
}

/// Returns the display key used to resolve a track's source logo: `local`
/// for files on disk and the provider id for remote tracks.
String trackSourceKey(LocalTrack track) =>
    track.isRemote ? track.remoteSource : 'local';

/// Returns the provider metadata map attached to a remote queue track.
Map<String, dynamic> _remoteRaw(LocalTrack track) {
  final payload = track.remotePayload;
  return payload ?? const <String, dynamic>{};
}

/// Finds the quality option matching the track's requested quality, if the
/// provider's option list has been loaded.
QualityOption? selectedQualityOption(
  LocalTrack track,
  List<QualityOption>? qualities,
) {
  if (!track.isRemote || qualities == null || qualities.isEmpty) return null;
  final value = track.remoteQuality.trim().isEmpty
      ? 'auto'
      : track.remoteQuality.trim();
  for (final option in qualities) {
    if (option.value == value) return option;
  }
  return null;
}

/// Effective bitrate in kbps from provider metadata, the selected quality
/// option, or a local file's byte size and duration. Returns 0 when unknown.
int trackBitrateKbps(LocalTrack track, {List<QualityOption>? qualities}) {
  if (!track.isRemote) {
    if (track.size <= 0 || track.duration <= 0) return 0;
    return (track.size * 8 / 1000 / track.duration).round();
  }
  final option = selectedQualityOption(track, qualities);
  if (option != null && option.value != 'auto' && option.bitrate > 0) {
    return option.bitrate;
  }
  final raw = _remoteRaw(track);
  final rawBitrate = raw['bitrate'];
  if (rawBitrate is num && rawBitrate > 0) return rawBitrate.toInt();
  if (rawBitrate is String) {
    final parsed = int.tryParse(rawBitrate.trim());
    if (parsed != null && parsed > 0) return parsed;
  }
  final rawSize = raw['size'];
  final size = rawSize is num && rawSize > 0 ? rawSize.toInt() : track.size;
  if (size > 0 && track.duration > 0) {
    return (size * 8 / 1000 / track.duration).round();
  }
  return _urlBitrateHint(track.path);
}

/// Some providers expose the actual CDN quality in the stream URL. Netease
/// encodes a `cdntag` token such as `quality_exhigh` (320 kbps) for the tier
/// that was really resolved, which fills the gap when list metadata has no
/// bitrate. Lossless tiers return 0 so callers show the lossless badge.
int _urlBitrateHint(String url) {
  if (url.isEmpty) return 0;
  try {
    final tag = Uri.tryParse(url)?.queryParameters['cdntag'] ?? '';
    if (tag.isEmpty) return 0;
    final padded = tag.padRight((tag.length + 3) & ~3, '=');
    final decoded = utf8
        .decode(base64Url.decode(padded), allowMalformed: true)
        .toLowerCase();
    if (decoded.contains('quality_standard')) return 128;
    if (decoded.contains('quality_higher')) return 192;
    if (decoded.contains('quality_exhigh')) return 320;
  } catch (_) {
    // URL format changed or is not a base64 token; keep bitrate unknown.
  }
  return 0;
}

/// File or resolved stream format such as `flac` or `mp3`.
String trackPlaybackFormat(
  LocalTrack track, {
  String resolvedFormat = '',
  List<QualityOption>? qualities,
}) {
  final resolved = _cleanFormat(resolvedFormat);
  if (resolved.isNotEmpty) return resolved;
  if (track.isRemote) {
    final raw = _remoteRaw(track);
    final rawExt = _cleanFormat('${raw['ext'] ?? ''}');
    if (rawExt.isNotEmpty) return rawExt;
    final option = selectedQualityOption(track, qualities);
    if (option != null && option.value != 'auto') {
      final optionFormat = _cleanFormat(option.format);
      if (optionFormat.isNotEmpty) return optionFormat;
    }
  }
  return _cleanFormat(track.format);
}

String _cleanFormat(String value) =>
    value.trim().replaceFirst(RegExp(r'^\.'), '').toLowerCase();

const _losslessFormats = <String>{
  'flac',
  'wav',
  'alac',
  'ape',
  'aiff',
  'dsf',
  'dff',
};

bool isLosslessFormat(String format) =>
    _losslessFormats.contains(format.toLowerCase());

/// Compact label shown beside the source in the now-playing top pill, e.g.
/// `320 kbps`, `无损`, `FLAC` or the selected provider quality label.
String playbackQualityBadge(
  LocalTrack track, {
  String resolvedFormat = '',
  String resolvedQuality = '',
  List<QualityOption>? qualities,
}) {
  final format = trackPlaybackFormat(
    track,
    resolvedFormat: resolvedFormat,
    qualities: qualities,
  );
  final bitrate = trackBitrateKbps(track, qualities: qualities);
  if (bitrate > 0) return '$bitrate kbps';
  if (isLosslessFormat(format)) return '无损';
  if (format.isNotEmpty) return format.toUpperCase();
  final option = selectedQualityOption(track, qualities);
  if (option != null && option.value != 'auto') {
    final label = option.label.trim();
    if (label.isNotEmpty) return label;
  }
  if (track.isRemote &&
      resolvedQuality.isNotEmpty &&
      resolvedQuality != 'auto') {
    return _qualityFallbackLabel(resolvedQuality);
  }
  return '';
}

String _qualityFallbackLabel(String value) {
  return switch (value.trim().toLowerCase()) {
    'preview' => '试听',
    'low' => '低音质',
    'standard' => '标准音质',
    'higher' => '较高音质',
    'high' => '高品质',
    'lossless' => '无损',
    'hires' => 'Hi-Res',
    'ultra' => '超高品质',
    'spatial' => '沉浸声',
    'vivid' => '臻音全景声',
    'atmos' => '杜比全景声',
    'atmos_51' => '全景声 5.1',
    'master' => '臻品母带',
    _ => value,
  };
}

/// Detailed quality summary used inside the source & quality sheet.
String playbackQualityDetail(
  LocalTrack track, {
  String resolvedFormat = '',
  String resolvedQuality = '',
  List<QualityOption>? qualities,
}) {
  final format = trackPlaybackFormat(
    track,
    resolvedFormat: resolvedFormat,
    qualities: qualities,
  );
  final bitrate = trackBitrateKbps(track, qualities: qualities);
  final parts = <String>[];
  final option = selectedQualityOption(track, qualities);
  if (option != null &&
      option.value != 'auto' &&
      option.label.trim().isNotEmpty) {
    parts.add(option.label.trim());
  } else if (track.isRemote && track.remoteQuality.trim().isNotEmpty) {
    final selected = track.remoteQuality.trim();
    if (selected != 'auto') parts.add(selected == 'preview' ? '试听' : selected);
  }
  if (format.isNotEmpty) parts.add(format.toUpperCase());
  if (bitrate > 0) {
    parts.add('$bitrate kbps');
  } else if (isLosslessFormat(format)) {
    parts.add('无损');
  } else if (track.isRemote &&
      resolvedQuality.isNotEmpty &&
      resolvedQuality != 'auto') {
    parts.add(_qualityFallbackLabel(resolvedQuality));
  }
  return parts.join(' · ');
}

String _normalizeMatchText(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll(RegExp(r'[\(（\[【].*?[\)）\]】]'), '');

List<String> _artistTokens(String value) => value
    .split(RegExp(r'[/,、&;；]'))
    .map(_normalizeMatchText)
    .where((token) => token.isNotEmpty)
    .toList();

bool _artistTokenMatches(String wanted, String candidate) {
  if (wanted == candidate) return true;
  if (wanted.length < 2 || candidate.length < 2) return false;
  return wanted.contains(candidate) || candidate.contains(wanted);
}

bool _artistMatches(List<String> wantedTokens, List<String> candidateTokens) {
  for (final wanted in wantedTokens) {
    for (final candidate in candidateTokens) {
      if (_artistTokenMatches(wanted, candidate)) return true;
    }
  }
  return false;
}

/// Picks the candidate most likely to be the same recording. The normalized
/// title and artist must both match; duration proximity chooses between
/// otherwise valid versions. Unrelated covers, live versions, and mismatched
/// artists are rejected rather than silently played.
RemoteTrack? bestSourceMatch(
  Iterable<RemoteTrack> candidates, {
  required String title,
  required String artist,
  required int duration,
  required String sourceId,
}) {
  final wantedTitle = _normalizeMatchText(title);
  if (wantedTitle.isEmpty) return null;
  final wantedArtists = _artistTokens(artist);
  RemoteTrack? best;
  var bestScore = 0.0;
  for (final candidate in candidates) {
    if (sourceId.isNotEmpty && candidate.source != sourceId) continue;
    final candidateTitle = _normalizeMatchText(candidate.name);
    if (candidateTitle != wantedTitle) continue;

    final candidateArtists = _artistTokens(candidate.artist);
    if (wantedArtists.isNotEmpty) {
      if (candidateArtists.isEmpty ||
          !_artistMatches(wantedArtists, candidateArtists)) {
        continue;
      }
    }

    final durationDifference = (duration > 0 && candidate.duration > 0)
        ? (duration - candidate.duration).abs()
        : null;
    if (durationDifference != null) {
      if (wantedArtists.isEmpty && durationDifference > 8) continue;
      if (durationDifference > 60) continue;
    }

    var score = 10.0;
    if (durationDifference != null) {
      if (durationDifference <= 3) {
        score += 4;
      } else if (durationDifference <= 8) {
        score += 2;
      }
    }
    if (candidate.isVip) score -= 0.5;
    if (score > bestScore) {
      bestScore = score;
      best = candidate;
    }
  }
  return bestScore >= 10 ? best : null;
}
