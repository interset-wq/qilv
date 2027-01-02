import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_response_cache.dart';
import 'm3u_import.dart';
import 'models.dart';
import 'user_error.dart';

export 'user_error.dart';
import 'play_history.dart';
import 'stats.dart';
import 'tag_write.dart';
import 'track_metadata_batch.dart';
import 'track_organize.dart';

part 'api_account.dart';
part 'api_assistant.dart';
part 'api_toolbox.dart';
part 'api_track_writes.dart';

class ApiClient {
  ApiClient({String? baseUrl, String? token, http.Client? client})
    : baseUrl =
          (baseUrl ??
                  const String.fromEnvironment(
                    'QILV_API_URL',
                    defaultValue: 'http://127.0.0.1:43821',
                  ))
              .replaceAll(RegExp(r'/$'), ''),
      token =
          token ??
          const String.fromEnvironment(
            'QILV_API_TOKEN',
            defaultValue: 'qilv-local-dev',
          ),
      _client = client ?? http.Client();

  final String baseUrl;
  final String token;
  final http.Client _client;
  final ApiResponseCache _cache = ApiResponseCache();

  static const _discoveryTtl = Duration(minutes: 5);
  static const _collectionTtl = Duration(minutes: 10);
  static const _categoryTtl = Duration(minutes: 30);
  static const _searchTtl = Duration(minutes: 2);

  Future<void> health() async {
    await _request('GET', '/api/v1/health');
  }

  Future<Map<String, dynamic>> librarySummary() =>
      _request('GET', '/api/v1/library/summary');

  Future<List<LocalTrack>> tracks({String query = ''}) async {
    final suffix = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final data = await _request('GET', '/api/v1/tracks$suffix');
    return _list(data, 'tracks').map(LocalTrack.fromJson).toList();
  }

  Future<List<LocalTrack>> favorites() async {
    final data = await _request('GET', '/api/v1/favorites');
    return _list(data, 'tracks').map(LocalTrack.fromJson).toList();
  }

  Future<PlayHistoryEntry> recordPlay(LocalTrack track) async {
    final data = await _request(
      'POST',
      '/api/v1/history',
      body: {'track': track.toJson()},
    );
    return PlayHistoryEntry.fromJson(data);
  }

  Future<List<PlayHistoryEntry>> playHistory({int limit = 50}) async {
    final data = await _request('GET', '/api/v1/history?limit=$limit');
    return _list(data, 'entries').map(PlayHistoryEntry.fromJson).toList();
  }

  Future<void> clearPlayHistory() async {
    await _request('DELETE', '/api/v1/history');
  }

  Future<void> recordListeningSession({
    required String sessionId,
    required LocalTrack track,
    required DateTime playedAt,
    required int listenedMs,
  }) async {
    await _request(
      'POST',
      '/api/v1/stats/plays',
      body: {
        'sessionId': sessionId,
        'track': track.toJson(),
        'playedAt': playedAt.toUtc().toIso8601String(),
        'listenedMs': listenedMs,
      },
    );
  }

  Future<ListeningStats> listeningStats({int? tzOffsetMinutes}) async {
    final offset = tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes;
    final data = await _request('GET', '/api/v1/stats?tzOffsetMinutes=$offset');
    return ListeningStats.fromJson(data);
  }

  Future<ListeningTrackDetail> listeningTrackStats(
    String trackKey, {
    int? tzOffsetMinutes,
  }) async {
    final offset = tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes;
    final data = await _request(
      'GET',
      '/api/v1/stats/track?key=${Uri.encodeQueryComponent(trackKey)}&tzOffsetMinutes=$offset',
    );
    return ListeningTrackDetail.fromJson(data);
  }

  Future<List<LibraryRoot>> roots() async {
    final data = await _request('GET', '/api/v1/library/roots');
    return _list(data, 'roots').map(LibraryRoot.fromJson).toList();
  }

  Future<List<PlaylistInfo>> playlists() async {
    final data = await _request('GET', '/api/v1/playlists');
    return _list(data, 'playlists').map(PlaylistInfo.fromJson).toList();
  }

  Future<int> scan(String path) async {
    final data = await _request(
      'POST',
      '/api/v1/library/scan',
      body: {if (path.isNotEmpty) 'path': path},
      timeout: const Duration(minutes: 5),
    );
    return (data['indexed'] as num?)?.toInt() ?? 0;
  }

  Future<List<LocalTrack>> toggleFavorite(String path) async {
    await _request('POST', '/api/v1/favorites/toggle', body: {'path': path});
    return favorites();
  }

  Future<int> setFavorites(List<String> paths, {required bool favorite}) async {
    final data = await _request(
      'POST',
      '/api/v1/favorites/batch',
      body: {'paths': paths, 'favorite': favorite},
    );
    return (data['updated'] as num?)?.toInt() ?? 0;
  }

  Future<int> deleteTracksFromLibrary(List<String> paths) async {
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/delete',
      body: {'paths': paths},
    );
    return (data['removed'] as num?)?.toInt() ?? 0;
  }

  Future<PlaylistInfo> createPlaylist(String name) async {
    final data = await _request(
      'POST',
      '/api/v1/playlists',
      body: {'name': name},
    );
    return PlaylistInfo.fromJson(data);
  }

  Future<void> addToPlaylist(int playlistId, List<String> paths) async {
    await _request(
      'POST',
      '/api/v1/playlists/$playlistId/tracks',
      body: {'paths': paths},
    );
  }

  Future<PlaylistInfo> renamePlaylist(int playlistId, String name) async {
    final data = await _request(
      'PATCH',
      '/api/v1/playlists/$playlistId',
      body: {'name': name},
    );
    return PlaylistInfo.fromJson(data);
  }

  Future<void> deletePlaylist(int playlistId) async {
    await _request('DELETE', '/api/v1/playlists/$playlistId');
  }

  Future<int> removeFromPlaylist(int playlistId, List<String> paths) async {
    final data = await _request(
      'POST',
      '/api/v1/playlists/$playlistId/tracks/remove',
      body: {'paths': paths},
    );
    return (data['removed'] as num?)?.toInt() ?? 0;
  }

  Future<void> reorderPlaylist(int playlistId, List<String> paths) async {
    await _request(
      'POST',
      '/api/v1/playlists/$playlistId/tracks/reorder',
      body: {'paths': paths},
    );
  }

  Future<List<LocalTrack>> playlistTracks(int playlistId) async {
    final data = await _request('GET', '/api/v1/playlists/$playlistId/tracks');
    return _list(data, 'tracks').map(LocalTrack.fromJson).toList();
  }

  Future<List<List<LocalTrack>>> duplicates() async {
    final data = await _request('GET', '/api/v1/toolbox/duplicates');
    return _list(data, 'groups')
        .map(
          (group) => (group as List)
              .whereType<Map>()
              .map(
                (item) => LocalTrack.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList(),
        )
        .toList();
  }

  Future<LocalTrack> updateTrackMetadata({
    required String path,
    required String title,
    required String artist,
    required String album,
    String coverUrl = '',
    String coverSource = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/tracks/metadata',
      body: {
        'path': path,
        'title': title,
        'artist': artist,
        'album': album,
        if (coverUrl.trim().isNotEmpty) 'coverUrl': coverUrl.trim(),
        if (coverUrl.trim().isNotEmpty && coverSource.trim().isNotEmpty)
          'coverSource': coverSource.trim(),
      },
      timeout: coverUrl.trim().isEmpty
          ? const Duration(seconds: 30)
          : const Duration(seconds: 45),
    );
    return LocalTrack.fromJson(data);
  }

  /// Applies optional title/artist/album changes to selected library tracks
  /// without rewriting audio files, tags, or covers.
  Future<TrackMetadataBatchSummary> updateLibraryTrackMetadataBatch(
    List<String> paths, {
    String? title,
    String? artist,
    String? album,
  }) async {
    final patch = TrackMetadataPatch(
      title: title,
      artist: artist,
      album: album,
    );
    if (patch.isEmpty) {
      throw const ApiException('请至少选择要修改的字段。', code: 'metadata_invalid');
    }
    final seconds = 30 + 2 * paths.length;
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/metadata/batch',
      body: {'paths': paths, ...patch.toJson()},
      timeout: Duration(seconds: seconds > 180 ? 180 : seconds),
    );
    return TrackMetadataBatchSummary.fromJson(data);
  }

  Future<String> trackLyrics(String path) async {
    final data = await _request(
      'GET',
      '/api/v1/tracks/lyrics?path=${Uri.encodeQueryComponent(path)}',
    );
    return '${data['lyrics'] ?? ''}';
  }

  Future<String> exportPlaylistM3u(int playlistId) =>
      _requestText('/api/v1/playlists/$playlistId/export?format=m3u');

  Future<M3uImportResult> importPlaylistM3u({
    required String name,
    required String content,
    String basePath = '',
    String conflictMode = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/playlists/import-m3u',
      body: {
        'name': name,
        'content': content,
        if (basePath.trim().isNotEmpty) 'basePath': basePath.trim(),
        if (conflictMode.trim().isNotEmpty) 'conflictMode': conflictMode.trim(),
      },
    );
    return M3uImportResult.fromJson(data);
  }

  Future<List<MusicSource>> sources() async =>
      (await sourceCatalog()).sources.where((source) => source.search).toList();

  Future<SourceCatalog> sourceCatalog() async {
    final data = await _request('GET', '/api/v1/sources');
    final rawOnline = data['online'];
    return SourceCatalog(
      sources: _list(data, 'sources').map(MusicSource.fromJson).toList(),
      online: rawOnline is Map
          ? OnlineState.fromJson(Map<String, dynamic>.from(rawOnline))
          : const OnlineState.disabled(),
    );
  }

  Future<OnlineState> setOnlineEnabled({
    required bool enabled,
    bool accepted = false,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/online',
      body: {'enabled': enabled, 'accepted': accepted},
    );
    return OnlineState.fromJson(data);
  }

  Future<List<QualityOption>> sourceQualities(
    String source, {
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/qualities',
      body: {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      timeout: const Duration(seconds: 50),
    );
    final raw = data['options'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => QualityOption.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<StreamInfo> resolveStream({
    required String source,
    required RemoteTrack track,
    required String quality,
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/stream',
      body: {
        'source': source,
        'song': track.toJson(),
        'quality': quality,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 35),
    );
    return StreamInfo.fromJson(data);
  }

  Future<String> fetchSourceLyrics({
    required String source,
    required RemoteTrack track,
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/lyrics',
      body: {
        'source': source,
        'song': track.toJson(),
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 35),
    );
    return '${data['lyrics'] ?? ''}';
  }

  Future<List<RemoteTopList>> sourceTopLists(
    String source, {
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/toplists',
      {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      ttl: _collectionTtl,
      timeout: const Duration(seconds: 35),
      refresh: refresh,
    );
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => RemoteTopList.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<List<RemoteTrack>> sourceHotSongs(
    String source, {
    String cookie = '',
    int limit = 20,
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/hot-songs',
      {
        'source': source,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: _discoveryTtl,
      timeout: const Duration(seconds: 40),
      refresh: refresh,
    );
    final raw = data['songs'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (item) => RemoteTrack.fromJson(
            Map<String, dynamic>.from(item),
            fallbackSource: source,
          ),
        )
        .toList();
  }

  Future<List<RemoteTrack>> sourceTopListSongs(
    String source,
    String id, {
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/toplist-songs',
      {
        'source': source,
        'id': id,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: _collectionTtl,
      timeout: const Duration(seconds: 50),
      refresh: refresh,
    );
    final raw = data['songs'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (item) => RemoteTrack.fromJson(
            Map<String, dynamic>.from(item),
            fallbackSource: source,
          ),
        )
        .toList();
  }

  Future<List<RemoteTrack>> sourcePlaylistSongs(
    String source,
    String id, {
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/playlist-songs',
      {
        'source': source,
        'id': id,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: _collectionTtl,
      timeout: const Duration(seconds: 50),
      refresh: refresh,
    );
    final raw = data['songs'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (item) => RemoteTrack.fromJson(
            Map<String, dynamic>.from(item),
            fallbackSource: source,
          ),
        )
        .toList();
  }

  Future<List<RemoteTrack>> sourceAlbumSongs(
    String source,
    String id, {
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/album-songs',
      {
        'source': source,
        'id': id,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: _collectionTtl,
      timeout: const Duration(seconds: 50),
      refresh: refresh,
    );
    final raw = data['songs'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (item) => RemoteTrack.fromJson(
            Map<String, dynamic>.from(item),
            fallbackSource: source,
          ),
        )
        .toList();
  }

  Future<ParsedSourceLink> parseSourceLink(
    String link, {
    String source = '',
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/parse-link',
      body: {
        if (source.trim().isNotEmpty) 'source': source,
        'link': link,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 50),
    );
    final raw = data['songs'];
    final detected = (data['source'] ?? source).toString();
    final tracks = raw is List
        ? raw
              .whereType<Map>()
              .map(
                (item) => RemoteTrack.fromJson(
                  Map<String, dynamic>.from(item),
                  fallbackSource: detected,
                ),
              )
              .toList()
        : <RemoteTrack>[];
    return ParsedSourceLink.fromJson(
      data,
      tracks: tracks,
      fallbackSource: detected,
    );
  }

  Future<String> detectSourceLink(String link) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/detect-link',
      body: {'link': link},
      timeout: const Duration(seconds: 15),
    );
    return (data['source'] ?? '').toString();
  }

  Future<List<PlaylistCategory>> sourcePlaylistCategories(
    String source, {
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/playlist-categories',
      {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      ttl: _categoryTtl,
      timeout: const Duration(seconds: 30),
      refresh: refresh,
    );
    final raw = data['categories'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (item) => PlaylistCategory.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList();
  }

  Future<List<RemotePlaylist>> sourceCategoryPlaylists(
    String source, {
    String categoryId = '',
    int page = 1,
    int limit = 30,
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/category-playlists',
      {
        'source': source,
        'categoryId': categoryId,
        'page': page,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: _discoveryTtl,
      timeout: const Duration(seconds: 30),
      refresh: refresh,
    );
    final raw = data['playlists'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => RemotePlaylist.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<List<RemotePlaylist>> sourceRecommendedPlaylists(
    String source, {
    int limit = 20,
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/recommended-playlists',
      {
        'source': source,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: _collectionTtl,
      timeout: const Duration(seconds: 30),
      refresh: refresh,
    );
    final raw = data['playlists'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => RemotePlaylist.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<List<RemotePlaylist>> sourceUserPlaylists(
    String source, {
    int page = 1,
    int limit = 30,
    String cookie = '',
    bool refresh = false,
  }) async {
    final data = await _cachedPost(
      '/api/v1/sources/user-playlists',
      {
        'source': source,
        'page': page,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      ttl: ApiClient._discoveryTtl,
      timeout: const Duration(seconds: 40),
      refresh: refresh,
    );
    final raw = data['playlists'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => RemotePlaylist.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<List<DownloadJob>> downloads() async {
    final data = await _request('GET', '/api/v1/downloads');
    return _list(data, 'downloads').map(DownloadJob.fromJson).toList();
  }

  Future<DownloadJob> createDownload({
    required String source,
    required RemoteTrack track,
    required String quality,
    String cookie = '',
    String filenameTemplate = '',
    String targetFormat = '',
    bool embedCover = true,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/downloads',
      body: {
        'source': source,
        'song': track.toJson(),
        'quality': quality,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
        if (filenameTemplate.trim().isNotEmpty)
          'filenameTemplate': filenameTemplate.trim(),
        if (targetFormat.trim().isNotEmpty) 'targetFormat': targetFormat.trim(),
        'embedCover': embedCover,
      },
      timeout: const Duration(seconds: 40),
    );
    return DownloadJob.fromJson(data);
  }

  Future<DownloadJob> finalizeDownload(String id) async => DownloadJob.fromJson(
    await _request('POST', '/api/v1/downloads/$id/finalize'),
  );

  Future<DownloadJob> publishDownload(
    String id, {
    required String uri,
    required String path,
  }) async => DownloadJob.fromJson(
    await _request(
      'POST',
      '/api/v1/downloads/$id/publish',
      body: {'uri': uri, 'path': path},
    ),
  );

  Future<DownloadJob> replaceConvertedDownload(
    String id, {
    required String path,
  }) async => DownloadJob.fromJson(
    await _request(
      'POST',
      '/api/v1/downloads/$id/replace',
      body: {'path': path},
      timeout: const Duration(seconds: 60),
    ),
  );

  /// Writes library display metadata (and an optional stored local cover) into
  /// existing local audio files in one batch.
  Future<TagWriteSummary> embedLibraryTrackTags(
    List<String> paths, {
    required bool embedCover,
  }) async {
    final seconds = 30 + 15 * paths.length;
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/embed-tags',
      body: {'paths': paths, 'embedCover': embedCover},
      timeout: Duration(seconds: seconds > 600 ? 600 : seconds),
    );
    return TagWriteSummary.fromJson(data);
  }

  /// Validates Android SAF tracks and computes destination relative paths
  /// without changing files.
  Future<List<ContentOrganizePlanItem>> planContentOrganize(
    List<String> paths, {
    required String template,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/organize/content/plan',
      body: {'paths': paths, 'template': template},
      timeout: const Duration(seconds: 60),
    );
    return _list(data, 'items').map(ContentOrganizePlanItem.fromJson).toList();
  }

  /// Renames or moves local library files according to a metadata template.
  /// Android SAF moves already performed by the native bridge are recorded in
  /// the same organize batch through [contentMoves].
  Future<TrackOrganizeSummary> organizeLibraryTracks(
    List<String> paths, {
    required String template,
    List<ContentOrganizeMove> contentMoves = const [],
  }) async {
    final seconds = 30 + 15 * (paths.length + contentMoves.length);
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/organize',
      body: {
        'paths': paths,
        'template': template,
        if (contentMoves.isNotEmpty)
          'contentMoves': [for (final move in contentMoves) move.toJson()],
      },
      timeout: Duration(seconds: seconds > 600 ? 600 : seconds),
    );
    return TrackOrganizeSummary.fromJson(data);
  }

  /// Returns pending moves for the latest undoable organize batch (or
  /// [batchId]) so Android SAF moves can be restored natively first.
  Future<TrackOrganizeUndoPlan> planUndoOrganizeLibraryTracks({
    int batchId = 0,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/organize/undo/plan',
      body: {if (batchId > 0) 'batchId': batchId},
      timeout: const Duration(seconds: 60),
    );
    return TrackOrganizeUndoPlan.fromJson(data);
  }

  /// Restores the latest organize batch, or a specific batch when [batchId]
  /// is provided, without overwriting files at the original paths. Android SAF
  /// moves are restored natively and committed through [contentRestores] and
  /// [contentFailures].
  Future<TrackOrganizeUndoSummary> undoOrganizeLibraryTracks({
    int batchId = 0,
    List<ContentOrganizeRestore> contentRestores = const [],
    List<ContentOrganizeFailure> contentFailures = const [],
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/library/tracks/organize/undo',
      body: {
        if (batchId > 0) 'batchId': batchId,
        if (contentRestores.isNotEmpty)
          'contentRestores': [
            for (final restore in contentRestores) restore.toJson(),
          ],
        if (contentFailures.isNotEmpty)
          'contentFailures': [
            for (final failure in contentFailures) failure.toJson(),
          ],
      },
      timeout: const Duration(seconds: 180),
    );
    return TrackOrganizeUndoSummary.fromJson(data);
  }

  Future<DownloadJob> pauseDownload(String id) async => DownloadJob.fromJson(
    await _request('POST', '/api/v1/downloads/$id/pause'),
  );

  Future<DownloadJob> resumeDownload(String id) async => DownloadJob.fromJson(
    await _request('POST', '/api/v1/downloads/$id/resume'),
  );

  Future<void> deleteDownload(String id) async {
    await _request('DELETE', '/api/v1/downloads/$id');
  }

  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) => _cachedPost(
    '/api/v1/search',
    {
      'query': query,
      'sources': sourceIds,
      if (credentials.isNotEmpty) 'credentials': credentials,
    },
    ttl: _searchTtl,
    timeout: const Duration(seconds: 25),
  );

  Future<Map<String, dynamic>> searchOnlineCollections(
    SearchKind kind,
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) {
    final segment = kind.endpointSegment;
    if (segment.isEmpty) {
      throw ArgumentError.value(kind, 'kind', 'Only album and playlist search');
    }
    return _cachedPost(
      '/api/v1/search/$segment',
      {
        'query': query,
        'sources': sourceIds,
        if (credentials.isNotEmpty) 'credentials': credentials,
      },
      ttl: _searchTtl,
      timeout: const Duration(seconds: 25),
    );
  }

  Future<Map<String, dynamic>> _cachedPost(
    String path,
    Map<String, dynamic> body, {
    required Duration ttl,
    required Duration timeout,
    bool refresh = false,
  }) {
    final key = '$path:${jsonEncode(body)}';
    return _cache.fetch(
      key,
      ttl,
      () => _request('POST', path, body: body, timeout: timeout),
      refresh: refresh,
    );
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = {
      'Accept': 'application/json',
      'X-Qilv-Token': token,
      if (body != null) 'Content-Type': 'application/json',
    };
    late http.Response response;
    try {
      if (method == 'POST') {
        response = await _client
            .post(uri, headers: headers, body: jsonEncode(body))
            .timeout(timeout);
      } else if (method == 'PATCH') {
        response = await _client
            .patch(uri, headers: headers, body: jsonEncode(body))
            .timeout(timeout);
      } else if (method == 'DELETE') {
        response = await _client.delete(uri, headers: headers).timeout(timeout);
      } else {
        response = await _client.get(uri, headers: headers).timeout(timeout);
      }
    } catch (error) {
      throw const ApiException('无法连接栖律核心，请确认服务正在运行后重试。');
    }
    dynamic decoded;
    if (response.bodyBytes.isNotEmpty) {
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        decoded = null;
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded is Map ? decoded['error'] : null;
      final message = error is Map ? error['message'] : error;
      final code = error is Map && error['code'] is String
          ? error['code'] as String
          : '';
      throw ApiException(
        message is String ? message : '请求失败 (${response.statusCode})',
        status: response.statusCode,
        code: code,
      );
    }
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{};
  }

  Future<String> _requestText(String path) async {
    final uri = Uri.parse('$baseUrl$path');
    late http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Accept': '*/*', 'X-Qilv-Token': token})
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      throw const ApiException('无法连接栖律核心，请确认服务正在运行后重试。');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = '请求失败 (${response.statusCode})';
      String code = '';
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final error = decoded is Map ? decoded['error'] : null;
        if (error is Map && error['message'] is String) {
          message = error['message'] as String;
        }
        if (error is Map && error['code'] is String) {
          code = error['code'] as String;
        }
      } catch (_) {}
      throw ApiException(message, status: response.statusCode, code: code);
    }
    return utf8.decode(response.bodyBytes);
  }

  List<Map<String, dynamic>> _list(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! List) return const [];
    return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  void close() {
    _cache.clear();
    _client.close();
  }
}
