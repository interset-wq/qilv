/// One picked M3U file ready to import.
class M3uImportSelection {
  const M3uImportSelection({
    required this.name,
    required this.content,
    this.basePath = '',
  });

  final String name;
  final String content;
  final String basePath;
}

/// Result of importing an M3U file into a local playlist.
class M3uImportResult {
  const M3uImportResult({
    required this.playlistId,
    required this.playlistName,
    required this.imported,
    required this.added,
    required this.duplicates,
    required this.skipped,
    required this.mode,
    this.missing = const [],
  });

  final int playlistId;
  final String playlistName;
  final int imported;
  final int added;
  final int duplicates;
  final int skipped;
  final String mode;
  final List<String> missing;

  factory M3uImportResult.fromJson(Map<String, dynamic> json) {
    final rawPlaylist = json['playlist'];
    final playlist = rawPlaylist is Map
        ? Map<String, dynamic>.from(rawPlaylist)
        : const <String, dynamic>{};
    final rawMissing = json['missing'];
    return M3uImportResult(
      playlistId: (playlist['id'] as num?)?.toInt() ?? 0,
      playlistName: '${playlist['name'] ?? ''}',
      imported: (json['imported'] as num?)?.toInt() ?? 0,
      added:
          (json['added'] as num?)?.toInt() ??
          (json['imported'] as num?)?.toInt() ??
          0,
      duplicates: (json['duplicates'] as num?)?.toInt() ?? 0,
      skipped: (json['skipped'] as num?)?.toInt() ?? 0,
      mode: '${json['mode'] ?? 'created'}',
      missing: rawMissing is List
          ? [for (final item in rawMissing) '$item']
          : const [],
    );
  }
}
