import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../theme/qilv_art.dart';

/// Best available artwork URL for a local or remote queue track.
String trackCoverUrl(LocalTrack track) {
  final direct = track.cover.trim();
  if (direct.isNotEmpty) return direct;
  final payload = track.remotePayload;
  final raw = payload?['cover'];
  return raw is String ? raw.trim() : '';
}

/// Network artwork with proxy caching, rounded clipping, and a deterministic
/// gradient fallback when the provider has no cover or loading fails.
class QilvCoverArt extends StatelessWidget {
  const QilvCoverArt({
    super.key,
    required this.seed,
    required this.size,
    this.coverUrl = '',
    this.source = '',
    this.width,
    this.radius,
    this.icon = Icons.music_note_rounded,
    this.fit = BoxFit.cover,
  });

  final Object seed;
  final double size;
  final String coverUrl;
  final String source;
  final double? width;
  final double? radius;
  final IconData icon;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final url = coverUrl.trim();
    final cornerRadius = radius ?? size * 0.25;
    final fallback = QilvCoverTile(
      seed: seed,
      size: size,
      width: width,
      radius: cornerRadius,
      icon: icon,
    );
    if (url.isEmpty) return fallback;
    final api = _maybeApi(context);
    final String requestUrl;
    final Map<String, String>? headers;
    if (url.startsWith('/api/')) {
      if (api == null) return fallback;
      requestUrl = '${api.baseUrl}$url';
      headers = {'X-Qilv-Token': api.token};
    } else if (api != null) {
      final query = Uri(
        queryParameters: {
          'url': url,
          if (source.trim().isNotEmpty) 'source': source.trim(),
        },
      ).query;
      requestUrl = '${api.baseUrl}/api/v1/covers?$query';
      headers = {'X-Qilv-Token': api.token};
    } else {
      requestUrl = url;
      headers = null;
    }
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final cacheWidth = (size * dpr).clamp(64.0, 1024.0).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: SizedBox(
        width: width ?? size,
        height: size,
        child: Image.network(
          requestUrl,
          headers: headers,
          width: width ?? size,
          height: size,
          fit: fit,
          cacheWidth: cacheWidth,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => fallback,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded) return child;
            return Stack(
              fit: StackFit.expand,
              children: [
                fallback,
                AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: child,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  ApiClient? _maybeApi(BuildContext context) {
    try {
      return Provider.of<ApiClient>(context, listen: false);
    } catch (_) {
      return null;
    }
  }
}

/// Cover widget for a queue track, choosing remote metadata or a stored local
/// cover automatically.
class QilvTrackCover extends StatelessWidget {
  const QilvTrackCover({
    super.key,
    required this.track,
    required this.size,
    this.width,
    this.radius,
    this.icon = Icons.music_note_rounded,
  });

  final LocalTrack track;
  final double size;
  final double? width;
  final double? radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return QilvCoverArt(
      seed: track.path.isNotEmpty ? track.path : track.title,
      size: size,
      width: width,
      radius: radius,
      icon: icon,
      coverUrl: trackCoverUrl(track),
      source: track.remoteSource,
    );
  }
}
