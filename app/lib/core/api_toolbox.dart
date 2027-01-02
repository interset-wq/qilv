part of 'api_client.dart';

/// A duplicate candidate group the user chose to hide from the inspector.
class IgnoredDuplicateGroup {
  const IgnoredDuplicateGroup({
    required this.title,
    required this.artist,
    required this.size,
    required this.ignoredAt,
  });

  final String title;
  final String artist;
  final int size;
  final DateTime ignoredAt;

  factory IgnoredDuplicateGroup.fromJson(Map<String, dynamic> json) {
    return IgnoredDuplicateGroup(
      title: '${json['title'] ?? ''}',
      artist: '${json['artist'] ?? ''}',
      size: (json['size'] as num?)?.toInt() ?? 0,
      ignoredAt:
          DateTime.tryParse('${json['ignoredAt'] ?? ''}')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// One local library track reported by the metadata-gap inspector.
class LibraryGapTrack {
  const LibraryGapTrack({
    required this.track,
    required this.missingCover,
    required this.missingLyrics,
    this.contentLyricsCheck = false,
  });

  final LocalTrack track;
  final bool missingCover;
  final bool missingLyrics;
  final bool contentLyricsCheck;

  factory LibraryGapTrack.fromJson(Map<String, dynamic> json) {
    final rawTrack = json['track'];
    return LibraryGapTrack(
      track: LocalTrack.fromJson(
        rawTrack is Map
            ? Map<String, dynamic>.from(rawTrack)
            : const <String, dynamic>{},
      ),
      missingCover: json['missingCover'] == true,
      missingLyrics: json['missingLyrics'] == true,
      contentLyricsCheck: json['contentLyricsCheck'] == true,
    );
  }
}

/// Summary of local tracks missing artwork or lyrics.
class LibraryGaps {
  const LibraryGaps({
    required this.tracks,
    required this.missingCover,
    required this.missingLyrics,
    required this.total,
    required this.truncated,
  });

  final List<LibraryGapTrack> tracks;
  final int missingCover;
  final int missingLyrics;
  final int total;
  final bool truncated;
}

/// Toolbox endpoints for backups and duplicate ignore state.
extension ApiClientToolbox on ApiClient {
  /// Removes a configured library folder and its indexed tracks while leaving
  /// files and Android documents untouched. Returns the number of removed
  /// track records.
  Future<int> removeLibraryRoot(String path) async {
    final data = await _request(
      'POST',
      '/api/v1/library/roots/remove',
      body: {'path': path},
    );
    return (data['removed'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, dynamic>> exportBackup() =>
      _request('GET', '/api/v1/backup');

  Future<Map<String, dynamic>> importBackup(Map<String, dynamic> backup) =>
      _request('POST', '/api/v1/backup', body: backup);

  Future<List<IgnoredDuplicateGroup>> ignoredDuplicateGroups() async {
    final data = await _request('GET', '/api/v1/toolbox/duplicates/ignored');
    return _list(data, 'groups')
        .whereType<Map>()
        .map(
          (item) =>
              IgnoredDuplicateGroup.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList();
  }

  Future<int> ignoreDuplicateGroup(List<String> paths) async {
    final data = await _request(
      'POST',
      '/api/v1/toolbox/duplicates/ignore',
      body: {'paths': paths},
    );
    return (data['ignored'] as num?)?.toInt() ?? 0;
  }

  Future<void> unignoreDuplicateGroup({
    required String title,
    required String artist,
    required int size,
  }) async {
    await _request(
      'POST',
      '/api/v1/toolbox/duplicates/unignore',
      body: {'title': title, 'artist': artist, 'size': size},
    );
  }

  Future<LibraryGaps> libraryGaps() async {
    final data = await _request('GET', '/api/v1/toolbox/library-gaps');
    return LibraryGaps(
      tracks: _list(data, 'tracks')
          .whereType<Map>()
          .map(
            (item) => LibraryGapTrack.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      missingCover: (data['missingCover'] as num?)?.toInt() ?? 0,
      missingLyrics: (data['missingLyrics'] as num?)?.toInt() ?? 0,
      total: (data['total'] as num?)?.toInt() ?? 0,
      truncated: data['truncated'] == true,
    );
  }

  Future<LocalTrack> saveTrackCover({
    required String path,
    required String coverUrl,
    String coverSource = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/tracks/cover',
      body: {
        'path': path,
        'url': coverUrl,
        if (coverSource.trim().isNotEmpty) 'source': coverSource.trim(),
      },
      timeout: const Duration(seconds: 30),
    );
    final rawTrack = data['track'];
    return LocalTrack.fromJson(
      rawTrack is Map
          ? Map<String, dynamic>.from(rawTrack)
          : const <String, dynamic>{},
    );
  }

  Future<void> saveTrackLyrics({
    required String path,
    required String lyrics,
  }) async {
    await _request(
      'POST',
      '/api/v1/tracks/lyrics',
      body: {'path': path, 'lyrics': lyrics},
      timeout: const Duration(seconds: 30),
    );
  }
}
