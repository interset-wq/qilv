import 'local_metadata.dart';
import 'models.dart';
import 'online_controller.dart';
import 'playback_source.dart';

/// Returns the highest-priority enabled online source match that has the
/// requested metadata capability (and a non-empty cover when [requireCover]
/// is set). Matching requires title and artist agreement and rejects
/// unrelated durations; preview-only sources are never used.
Future<RemoteTrack?> findCompletionMatch(
  OnlineController online,
  LocalTrack track, {
  bool requireCover = false,
  bool requireLyrics = false,
}) async {
  if (!online.online.enabled) return null;
  final query = metadataSearchQuery(title: track.title, artist: track.artist);
  if (query.isEmpty) return null;
  final sources = [
    for (final source in online.activeSources)
      if (source.search &&
          (source.capabilities?.previewOnly != true) &&
          (requireLyrics
              ? source.capabilities?.lyrics == true
              : (source.capabilities?.metadata ?? false)))
        source,
  ];
  if (sources.isEmpty) return null;
  final result = await online.api.searchOnline(query, [
    for (final source in sources) source.id,
  ], credentials: online.nonEmptyCredentials);
  final groups = result['groups'];
  if (groups is! List) return null;
  final candidates = <RemoteTrack>[];
  for (final rawGroup in groups.whereType<Map>()) {
    final group = Map<String, dynamic>.from(rawGroup);
    final sourceId = '${group['source'] ?? ''}';
    final songs = group['songs'];
    if (songs is! List) continue;
    for (final rawSong in songs.whereType<Map>()) {
      final remote = RemoteTrack.fromJson(
        Map<String, dynamic>.from(rawSong),
        fallbackSource: sourceId,
      );
      if (remote.id.isNotEmpty) candidates.add(remote);
    }
  }
  for (final source in sources) {
    final sourceCandidates = [
      for (final candidate in candidates)
        if (candidate.source == source.id &&
            (!requireCover || candidate.cover.trim().isNotEmpty))
          candidate,
    ];
    if (sourceCandidates.isEmpty) continue;
    final match = bestSourceMatch(
      sourceCandidates,
      title: track.title,
      artist: track.artist,
      duration: track.duration,
      sourceId: source.id,
    );
    if (match != null) return match;
  }
  return null;
}
