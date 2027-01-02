part of 'api_client.dart';

/// Local file metadata embedding helper kept out of the main API client.
extension ApiClientFileMetadata on ApiClient {
  Future<Map<String, dynamic>> embedFileMetadata({
    required String path,
    required String title,
    required String artist,
    required String album,
    required bool embedCover,
    String trackPath = '',
    String coverUrl = '',
    String coverSource = '',
  }) => _request(
    'POST',
    '/api/v1/files/embed-metadata',
    body: {
      'path': path,
      'title': title,
      'artist': artist,
      'album': album,
      'embedCover': embedCover,
      if (trackPath.trim().isNotEmpty) 'trackPath': trackPath.trim(),
      if (coverUrl.trim().isNotEmpty) 'coverUrl': coverUrl.trim(),
      if (coverSource.trim().isNotEmpty) 'coverSource': coverSource.trim(),
    },
    timeout: const Duration(seconds: 60),
  );

  /// Updates a track's indexed byte size after writing tags through an Android
  /// content URI.
  Future<void> updateTrackSize({
    required String path,
    required int size,
  }) async {
    await _request(
      'POST',
      '/api/v1/library/tracks/size',
      body: {'path': path, 'size': size},
    );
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
    return response.bodyBytes;
  }
}
