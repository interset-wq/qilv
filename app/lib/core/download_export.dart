import 'models.dart';

/// Suggested filename when exporting a completed download.
String downloadExportFileName(DownloadJob job) {
  String safe(String value) => value
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final artistPart = safe(job.artist);
  final namePart = safe(job.name);
  final baseName = [
    if (artistPart.isNotEmpty) artistPart,
    if (namePart.isNotEmpty) namePart,
  ].join(' - ');
  final ext = job.format.trim().replaceAll(RegExp(r'^\.+'), '').toLowerCase();
  final fallback = baseName.isEmpty ? job.songId.trim() : baseName;
  final resolved = fallback.isEmpty ? 'track' : fallback;
  return ext.isEmpty ? resolved : '$resolved.$ext';
}

/// MIME type used when saving an exported download.
String downloadExportMimeType(DownloadJob job) {
  final ext = job.format.trim().replaceAll(RegExp(r'^\.+'), '').toLowerCase();
  return switch (ext) {
    'mp3' => 'audio/mpeg',
    'flac' => 'audio/flac',
    'm4a' || 'aac' || 'mp4' => 'audio/mp4',
    'ogg' || 'oga' => 'audio/ogg',
    'wav' => 'audio/wav',
    'ape' => 'audio/ape',
    _ => 'application/octet-stream',
  };
}
