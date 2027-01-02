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

/// Toolbox endpoints for backups and duplicate ignore state.
extension ApiClientToolbox on ApiClient {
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
}
