import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.status = 0});

  final String message;
  final int status;

  @override
  String toString() => message;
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

  Future<List<LocalTrack>> tracks({String query = ''}) async {
    final suffix = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final data = await _request('GET', '/api/v1/tracks$suffix');
    return _list(data, 'tracks').map(LocalTrack.fromJson).toList();
  }

  Future<List<LocalTrack>> favorites() async {
    final data = await _request('GET', '/api/v1/favorites');
    return _list(data, 'tracks').map(LocalTrack.fromJson).toList();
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
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/tracks/metadata',
      body: {'path': path, 'title': title, 'artist': artist, 'album': album},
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

  Future<List<MusicSource>> sources() async {
    final data = await _request('GET', '/api/v1/sources');
    return _list(
      data,
      'sources',
    ).map(MusicSource.fromJson).where((source) => source.search).toList();
  }

  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds,
  ) async => _request(
    'POST',
    '/api/v1/search',
    body: {'query': query, 'sources': sourceIds},
    timeout: const Duration(seconds: 25),
  );

  Future<String> chat({
    required String baseUrl,
    required String model,
    required String apiKey,
    required List<AssistantMessage> messages,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/chat',
      body: {
        'config': {'baseUrl': baseUrl, 'model': model, 'apiKey': apiKey},
        'messages': messages.map((message) => message.toJson()).toList(),
      },
      timeout: const Duration(seconds: 70),
    );
    return '${data['answer'] ?? ''}';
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
      throw ApiException(
        message is String ? message : '请求失败 (${response.statusCode})',
        status: response.statusCode,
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
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final error = decoded is Map ? decoded['error'] : null;
        if (error is Map && error['message'] is String) {
          message = error['message'] as String;
        }
      } catch (_) {}
      throw ApiException(message, status: response.statusCode);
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
