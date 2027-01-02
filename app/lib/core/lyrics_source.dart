import 'android_library_bridge.dart';
import 'api_client.dart';
import 'models.dart';
import 'online_controller.dart';
import 'playback_source.dart';

/// Reads local lyrics for [path]: filesystem tracks go through the core's
/// sidecar/embedded reader, while Android SAF `content://` documents read a
/// same-name `.lrc` sidecar through the native bridge.
Future<String> loadLocalTrackLyrics(ApiClient api, String path) async {
  final trimmed = path.trim();
  if (trimmed.toLowerCase().startsWith('content://')) {
    const bridge = AndroidLibraryBridge();
    if (!bridge.isAndroid) return '';
    try {
      return await bridge.readTrackLyrics(trimmed);
    } catch (_) {
      return '';
    }
  }
  return api.trackLyrics(trimmed);
}

/// Finds the best online provider track whose lyrics can be used for [track].
/// When [preferredSource] is empty the user's enabled source priority is used.
Future<RemoteTrack?> resolveRemoteLyricsTrack(
  OnlineController online,
  LocalTrack track, {
  String preferredSource = '',
}) async {
  final payload = track.remotePayload;
  if (track.isRemote &&
      payload != null &&
      (preferredSource.isEmpty || preferredSource == track.remoteSource)) {
    return RemoteTrack.fromJson(
      Map<String, dynamic>.from(payload),
      fallbackSource: track.remoteSource,
    );
  }
  if (track.path.startsWith('http')) return null;
  final preferred = preferredSource.trim();
  final sources = [
    for (final source in online.activeSources)
      if (source.capabilities?.lyrics == true &&
          source.capabilities?.search == true &&
          (preferred.isNotEmpty
              ? source.id == preferred
              : (source.capabilities?.previewOnly != true ||
                    (track.isRemote && source.id == track.remoteSource))))
        source,
  ];
  if (sources.isEmpty) return null;
  final result = await online.api.searchOnline(
    [track.title, track.artist].where((v) => v.trim().isNotEmpty).join(' '),
    [for (final source in sources) source.id],
    credentials: online.nonEmptyCredentials,
  );
  final groups = result['groups'];
  if (groups is! List) return null;
  final candidates = <RemoteTrack>[];
  for (final group in groups.whereType<Map>()) {
    final sourceId = '${group['source'] ?? ''}';
    final songs = group['songs'];
    if (songs is! List) continue;
    for (final song in songs.whereType<Map>()) {
      final remote = RemoteTrack.fromJson(
        Map<String, dynamic>.from(song),
        fallbackSource: sourceId,
      );
      if (remote.id.isNotEmpty) candidates.add(remote);
    }
  }
  if (candidates.isEmpty) return null;
  return bestSourceMatch(
        candidates,
        title: track.title,
        artist: track.artist,
        duration: track.duration,
        sourceId: preferred,
      ) ??
      candidates.first;
}

/// Loads lyrics from the current provider for a remote track, or searches
/// enabled providers as a fallback for local tracks without local lyrics.
Future<String> loadOnlineLyrics(
  OnlineController online,
  LocalTrack track, {
  String preferredSource = '',
}) async {
  if (!online.online.enabled) return '';
  final remote = await resolveRemoteLyricsTrack(
    online,
    track,
    preferredSource: preferredSource,
  );
  if (remote == null) return '';
  if (online.sourceById(remote.source)?.capabilities?.lyrics != true) return '';
  return online.fetchLyrics(remote);
}
