import 'models.dart';

/// Returns the best available artwork URL stored on a local or remote track.
String? notificationCoverUrl(LocalTrack track) {
  final direct = track.cover.trim();
  if (direct.isNotEmpty) return direct;
  final raw = track.remotePayload?['cover'];
  if (raw is String && raw.trim().isNotEmpty) return raw.trim();
  return null;
}

/// Builds the authenticated local-core URL used to fetch notification artwork.
///
/// Remote covers go through the core proxy so provider headers and caching are
/// applied; local covers use the token-protected track cover endpoint.
Uri? notificationArtworkRequest({
  required String cover,
  required String baseUrl,
  String source = '',
}) {
  final trimmed = cover.trim();
  final base = baseUrl.trim().replaceAll(RegExp(r'/$'), '');
  if (trimmed.isEmpty || base.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.scheme == 'http' || uri.scheme == 'https') {
    return Uri.parse('$base/api/v1/covers').replace(
      queryParameters: {
        'url': trimmed,
        if (source.trim().isNotEmpty) 'source': source.trim(),
      },
    );
  }
  if (trimmed.startsWith('/api/')) return Uri.parse('$base$trimmed');
  return null;
}
