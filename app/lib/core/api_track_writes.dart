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
}
