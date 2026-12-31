import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'play_history.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.status = 0, this.code = ''});

  final String message;
  final int status;
  final String code;

  @override
  String toString() => message;

  /// Returns a user-facing message that prefers known API error codes.
  String get friendlyMessage =>
      code.isEmpty ? message : onlineErrorText(code, message);
}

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

  Future<String> trackLyrics(String path) async {
    final data = await _request(
      'GET',
      '/api/v1/tracks/lyrics?path=${Uri.encodeQueryComponent(path)}',
    );
    return '${data['lyrics'] ?? ''}';
  }

  Future<Map<String, dynamic>> exportBackup() =>
      _request('GET', '/api/v1/backup');

  Future<Map<String, dynamic>> importBackup(Map<String, dynamic> backup) =>
      _request('POST', '/api/v1/backup', body: backup);

  Future<String> exportPlaylistM3u(int playlistId) =>
      _requestText('/api/v1/playlists/$playlistId/export?format=m3u');

  Future<Map<String, dynamic>> importPlaylistM3u({
    required String name,
    required String content,
    String basePath = '',
  }) => _request(
    'POST',
    '/api/v1/playlists/import-m3u',
    body: {
      'name': name,
      'content': content,
      if (basePath.trim().isNotEmpty) 'basePath': basePath.trim(),
    },
  );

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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/toplists',
      body: {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      timeout: const Duration(seconds: 35),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/hot-songs',
      body: {
        'source': source,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 40),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/toplist-songs',
      body: {
        'source': source,
        'id': id,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 50),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/playlist-songs',
      body: {
        'source': source,
        'id': id,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 50),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/album-songs',
      body: {
        'source': source,
        'id': id,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 50),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/playlist-categories',
      body: {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      timeout: const Duration(seconds: 30),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/category-playlists',
      body: {
        'source': source,
        'categoryId': categoryId,
        'page': page,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 30),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/recommended-playlists',
      body: {
        'source': source,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 30),
    );
    final raw = data['playlists'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => RemotePlaylist.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<QRLoginSession> createQRLogin(
    String source, {
    String loginType = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/qr-login/create',
      body: {
        'source': source,
        if (loginType.trim().isNotEmpty) 'loginType': loginType,
      },
      timeout: const Duration(seconds: 35),
    );
    return QRLoginSession.fromJson(data);
  }

  Future<QRLoginResult> checkQRLogin(
    String source,
    String key, {
    String loginType = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/qr-login/check',
      body: {
        'source': source,
        'key': key,
        if (loginType.trim().isNotEmpty) 'loginType': loginType,
      },
      timeout: const Duration(seconds: 35),
    );
    return QRLoginResult.fromJson(data);
  }

  Future<AccountStatus> sourceAccountStatus(
    String source, {
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/account-status',
      body: {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      timeout: const Duration(seconds: 25),
    );
    return AccountStatus.fromJson(data);
  }

  Future<List<RemotePlaylist>> sourceUserPlaylists(
    String source, {
    int page = 1,
    int limit = 30,
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/user-playlists',
      body: {
        'source': source,
        'page': page,
        'limit': limit,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 40),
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/downloads',
      body: {
        'source': source,
        'song': track.toJson(),
        'quality': quality,
        if (cookie.trim().isNotEmpty) 'cookie': cookie,
      },
      timeout: const Duration(seconds: 40),
    );
    return DownloadJob.fromJson(data);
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

  /// Fetches the original bytes of a completed download for user export.
  Future<Uint8List> downloadFileBytes(String id) async {
    final uri = Uri.parse('$baseUrl/api/v1/downloads/$id/file');
    late http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Accept': '*/*', 'X-Qilv-Token': token})
          .timeout(const Duration(minutes: 5));
    } catch (error) {
      throw ApiException('无法连接栖律核心：$error');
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
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async => _request(
    'POST',
    '/api/v1/search',
    body: {
      'query': query,
      'sources': sourceIds,
      if (credentials.isNotEmpty) 'credentials': credentials,
    },
    timeout: const Duration(seconds: 25),
  );

  Future<Map<String, dynamic>> searchOnlineCollections(
    SearchKind kind,
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async {
    final segment = kind.endpointSegment;
    if (segment.isEmpty) {
      throw ArgumentError.value(kind, 'kind', 'Only album and playlist search');
    }
    return _request(
      'POST',
      '/api/v1/search/$segment',
      body: {
        'query': query,
        'sources': sourceIds,
        if (credentials.isNotEmpty) 'credentials': credentials,
      },
      timeout: const Duration(seconds: 25),
    );
  }

  Future<String> testAssistant({
    required String baseUrl,
    required String model,
    required String apiKey,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/test',
      body: {
        'config': {'baseUrl': baseUrl, 'model': model, 'apiKey': apiKey},
      },
      timeout: const Duration(seconds: 50),
    );
    return '${data['answer'] ?? ''}';
  }

  Future<String> chat({
    required String baseUrl,
    required String model,
    required String apiKey,
    required List<AssistantMessage> messages,
    bool includeLibrary = false,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/chat',
      body: {
        'config': {
          'baseUrl': baseUrl,
          'model': model,
          'apiKey': apiKey,
          'includeLibrary': includeLibrary,
        },
        'messages': messages.map((message) => message.toJson()).toList(),
      },
      timeout: const Duration(seconds: 70),
    );
    return '${data['answer'] ?? ''}';
  }

  /// Executes or cancels a pending assistant write-tool confirmation.
  Future<AssistantConfirmOutcome> confirmAssistant({
    required String id,
    required bool approved,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/confirm',
      body: {'id': id, 'approved': approved},
      timeout: const Duration(seconds: 50),
    );
    return AssistantConfirmOutcome.fromJson(data);
  }

  Future<List<Map<String, dynamic>>> assistantAudit() async {
    final data = await _request('GET', '/api/v1/assistant/audit');
    return _list(
      data,
      'entries',
    ).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> clearAssistantAudit() =>
      _request('POST', '/api/v1/assistant/audit/clear');

  /// Streams typed assistant events (deltas, tool statuses, confirmations).
  Stream<AssistantEvent> chatStream({
    required String baseUrl,
    required String model,
    required String apiKey,
    required List<AssistantMessage> messages,
    bool includeLibrary = false,
    Map<String, bool> tools = const {},
    bool enableWrites = false,
  }) async* {
    final client = http.Client();
    try {
      final request = http.Request(
        'POST',
        Uri.parse('$baseUrl/api/v1/assistant/chat/stream'),
      );
      request.headers.addAll({
        'Accept': 'text/event-stream',
        'Content-Type': 'application/json',
        'X-Qilv-Token': token,
      });
      request.body = jsonEncode({
        'config': {
          'baseUrl': baseUrl,
          'model': model,
          'apiKey': apiKey,
          'includeLibrary': includeLibrary,
          'tools': tools,
          'enableWrites': enableWrites,
        },
        'messages': messages.map((message) => message.toJson()).toList(),
      });
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.stream.bytesToString();
        String message = '请求失败 (${response.statusCode})';
        String errorCode = '';
        try {
          final decoded = jsonDecode(body);
          final error = decoded is Map ? decoded['error'] : null;
          if (error is Map && error['message'] is String) {
            message = error['message'] as String;
          }
          if (error is Map && error['code'] is String) {
            errorCode = error['code'] as String;
          }
        } catch (_) {}
        throw ApiException(
          message,
          status: response.statusCode,
          code: errorCode,
        );
      }
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload.isEmpty) continue;
        final dynamic decoded;
        try {
          decoded = jsonDecode(payload);
        } catch (_) {
          continue;
        }
        if (decoded is! Map) continue;
        final event = AssistantEvent.fromJson(
          Map<String, dynamic>.from(decoded),
        );
        if (event.error.isNotEmpty) {
          throw ApiException(event.error);
        }
        if (event.type == 'delta' && event.delta.isEmpty) continue;
        if (event.type.isEmpty) continue;
        yield event;
      }
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException('无法连接栖律核心：$error');
    } finally {
      client.close();
    }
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
      throw ApiException('无法连接栖律核心：$error');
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
      throw ApiException('无法连接栖律核心：$error');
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

  void close() => _client.close();
}
