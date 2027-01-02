const defaultOrganizeTemplate = '{artist} - {title}';

const organizeTemplatePresets = <String>[
  '{artist} - {title}',
  '{title} - {artist}',
  '{title}',
  '{artist}/{title}',
  '{artist}/{album}/{title}',
];

/// Result of organizing or renaming one local file.
class TrackOrganizeItemResult {
  const TrackOrganizeItemResult({
    required this.path,
    this.newPath = '',
    required this.status,
    this.code = '',
    this.message = '',
  });

  final String path;
  final String newPath;
  final String status;
  final String code;
  final String message;

  bool get isRenamed => status == 'renamed';

  bool get isUnchanged => status == 'unchanged';

  bool get isSkipped => status == 'skipped';

  bool get isFailed => !isRenamed && !isUnchanged && !isSkipped;

  factory TrackOrganizeItemResult.fromJson(Map<String, dynamic> json) =>
      TrackOrganizeItemResult(
        path: '${json['path'] ?? ''}',
        newPath: '${json['newPath'] ?? ''}',
        status: '${json['status'] ?? ''}',
        code: '${json['code'] ?? ''}',
        message: '${json['message'] ?? ''}',
      );
}

/// Aggregate response of a batch file organize request.
class TrackOrganizeSummary {
  const TrackOrganizeSummary({
    required this.renamed,
    required this.unchanged,
    required this.skipped,
    required this.failed,
    this.batchId = 0,
    this.results = const [],
  });

  final int renamed;
  final int unchanged;
  final int skipped;
  final int failed;
  final int batchId;
  final List<TrackOrganizeItemResult> results;

  bool get canUndo => renamed > 0 && batchId > 0;

  factory TrackOrganizeSummary.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return TrackOrganizeSummary(
      renamed: (json['renamed'] as num?)?.toInt() ?? 0,
      unchanged: (json['unchanged'] as num?)?.toInt() ?? 0,
      skipped: (json['skipped'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      batchId: (json['batchId'] as num?)?.toInt() ?? 0,
      results: rawResults is List
          ? [
              for (final item in rawResults)
                if (item is Map)
                  TrackOrganizeItemResult.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ]
          : const [],
    );
  }
}

/// Result of restoring one moved file during undo.
class TrackOrganizeUndoItemResult {
  const TrackOrganizeUndoItemResult({
    required this.path,
    this.restoredPath = '',
    required this.status,
    this.code = '',
    this.message = '',
  });

  final String path;
  final String restoredPath;
  final String status;
  final String code;
  final String message;

  bool get isRestored => status == 'restored';

  bool get isFailed => !isRestored;

  factory TrackOrganizeUndoItemResult.fromJson(Map<String, dynamic> json) =>
      TrackOrganizeUndoItemResult(
        path: '${json['path'] ?? ''}',
        restoredPath: '${json['restoredPath'] ?? ''}',
        status: '${json['status'] ?? ''}',
        code: '${json['code'] ?? ''}',
        message: '${json['message'] ?? ''}',
      );
}

/// Aggregate response of an undo-organize request.
class TrackOrganizeUndoSummary {
  const TrackOrganizeUndoSummary({
    required this.batchId,
    required this.restored,
    required this.failed,
    this.results = const [],
  });

  final int batchId;
  final int restored;
  final int failed;
  final List<TrackOrganizeUndoItemResult> results;

  Map<String, String> get restoredRenames => {
    for (final result in results)
      if (result.isRestored &&
          result.path.isNotEmpty &&
          result.restoredPath.isNotEmpty)
        result.path: result.restoredPath,
  };

  factory TrackOrganizeUndoSummary.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return TrackOrganizeUndoSummary(
      batchId: (json['batchId'] as num?)?.toInt() ?? 0,
      restored: (json['restored'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      results: rawResults is List
          ? [
              for (final item in rawResults)
                if (item is Map)
                  TrackOrganizeUndoItemResult.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ]
          : const [],
    );
  }
}

/// Client-side preview for the organize template dialog. The backend is the
/// source of truth, but this mirrors its sanitizing and empty-segment rules.
String renderOrganizePathPreview({
  required String template,
  required String title,
  String artist = '',
  String album = '',
  String id = '',
  String extension = 'mp3',
}) {
  final normalized = template.trim().replaceAll('\\', '/');
  final replacements = <String, String>{
    '{title}': _sanitizeOrganizeValue(title),
    '{TITLE}': _sanitizeOrganizeValue(title),
    '{artist}': _sanitizeOrganizeValue(artist),
    '{ARTIST}': _sanitizeOrganizeValue(artist),
    '{album}': _sanitizeOrganizeValue(album),
    '{ALBUM}': _sanitizeOrganizeValue(album),
    '{id}': _sanitizeOrganizeValue(id),
    '{ID}': _sanitizeOrganizeValue(id),
  };
  final segments = <String>[];
  for (final raw in normalized.split('/')) {
    final trimmed = raw.trim();
    if (trimmed == '.' || trimmed == '..') return '模板无效';
    var rendered = raw;
    for (final entry in replacements.entries) {
      rendered = rendered.replaceAll(entry.key, entry.value);
    }
    var segment = rendered.replaceAll(RegExp(r'\s+'), ' ').trim();
    segment = segment.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
    segment = segment.replaceAll(RegExp(r'^[\s\-_.]+|[\s\-_.]+$'), '');
    if (segment.isEmpty) continue;
    if (_windowsReservedName(segment)) segment = '_$segment';
    final runes = segment.runes.toList();
    if (runes.length > 120) {
      segment = String.fromCharCodes(runes.take(120));
      segment = segment.replaceAll(RegExp(r'[\s\-_.]+$'), '');
    }
    if (segment.isNotEmpty) segments.add(segment);
  }
  if (segments.isEmpty) return '模板无效';
  final ext = extension.trim().toLowerCase().replaceFirst('.', '');
  if (ext.isNotEmpty) segments[segments.length - 1] = '${segments.last}.$ext';
  return segments.join('/');
}

String _sanitizeOrganizeValue(String value) {
  final collapsed = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  return collapsed.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
}

bool _windowsReservedName(String value) {
  var base = value.trim().toUpperCase();
  final dot = base.indexOf('.');
  if (dot >= 0) base = base.substring(0, dot);
  if (base == 'CON' || base == 'PRN' || base == 'AUX' || base == 'NUL') {
    return true;
  }
  if (base.length == 4 &&
      (base.startsWith('COM') || base.startsWith('LPT')) &&
      base[3].codeUnitAt(0) >= 49 &&
      base[3].codeUnitAt(0) <= 57) {
    return true;
  }
  return false;
}

/// Result of planning one Android SAF content URI organize operation.
class ContentOrganizePlanItem {
  const ContentOrganizePlanItem({
    required this.path,
    required this.status,
    this.code = '',
    this.message = '',
    this.base = '',
    this.relativePath = '',
  });

  final String path;
  final String status;
  final String code;
  final String message;
  final String base;
  final String relativePath;

  bool get isReady => status == 'ready';

  factory ContentOrganizePlanItem.fromJson(Map<String, dynamic> json) =>
      ContentOrganizePlanItem(
        path: '${json['path'] ?? ''}',
        status: '${json['status'] ?? ''}',
        code: '${json['code'] ?? ''}',
        message: '${json['message'] ?? ''}',
        base: '${json['base'] ?? ''}',
        relativePath: '${json['relativePath'] ?? ''}',
      );
}

/// One successful Android SAF move reported to the core for index re-keying.
class ContentOrganizeMove {
  const ContentOrganizeMove({
    required this.oldPath,
    required this.newPath,
    this.oldRelativePath = '',
    this.newRelativePath = '',
  });

  final String oldPath;
  final String newPath;
  final String oldRelativePath;
  final String newRelativePath;

  Map<String, dynamic> toJson() => {
    'oldPath': oldPath,
    'newPath': newPath,
    'oldRelativePath': oldRelativePath,
    'newRelativePath': newRelativePath,
  };
}

/// One pending move returned by the undo-plan endpoint.
class TrackOrganizeUndoMove {
  const TrackOrganizeUndoMove({
    required this.position,
    required this.kind,
    required this.oldPath,
    required this.newPath,
    this.oldRelativePath = '',
    this.newRelativePath = '',
  });

  final int position;
  final String kind;
  final String oldPath;
  final String newPath;
  final String oldRelativePath;
  final String newRelativePath;

  bool get isContent => kind == 'content';

  factory TrackOrganizeUndoMove.fromJson(Map<String, dynamic> json) =>
      TrackOrganizeUndoMove(
        position: (json['position'] as num?)?.toInt() ?? 0,
        kind: '${json['kind'] ?? 'file'}',
        oldPath: '${json['oldPath'] ?? ''}',
        newPath: '${json['newPath'] ?? ''}',
        oldRelativePath: '${json['oldRelativePath'] ?? ''}',
        newRelativePath: '${json['newRelativePath'] ?? ''}',
      );
}

/// Pending moves returned before undo executes on the Android client.
class TrackOrganizeUndoPlan {
  const TrackOrganizeUndoPlan({required this.batchId, this.moves = const []});

  final int batchId;
  final List<TrackOrganizeUndoMove> moves;

  factory TrackOrganizeUndoPlan.fromJson(Map<String, dynamic> json) {
    final rawMoves = json['moves'];
    return TrackOrganizeUndoPlan(
      batchId: (json['batchId'] as num?)?.toInt() ?? 0,
      moves: rawMoves is List
          ? [
              for (final item in rawMoves)
                if (item is Map)
                  TrackOrganizeUndoMove.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ]
          : const [],
    );
  }
}

/// One SAF move restored by the native bridge before undo commit.
class ContentOrganizeRestore {
  const ContentOrganizeRestore({
    required this.path,
    required this.restoredPath,
  });

  final String path;
  final String restoredPath;

  Map<String, dynamic> toJson() => {'path': path, 'restoredPath': restoredPath};
}

/// One SAF move the native bridge could not restore.
class ContentOrganizeFailure {
  const ContentOrganizeFailure({
    required this.path,
    required this.code,
    this.message = '',
  });

  final String path;
  final String code;
  final String message;

  Map<String, dynamic> toJson() => {
    'path': path,
    'code': code,
    'message': message,
  };
}

/// Reports whether [path] is an Android SAF tree document URI. MediaStore
/// `content://media/...` URIs are not folder documents and are excluded.
bool isSafContentUriPath(String path) {
  final uri = Uri.tryParse(path.trim());
  if (uri == null || uri.scheme != 'content' || uri.host.isEmpty) return false;
  final segments = uri.pathSegments;
  return segments.length >= 4 &&
      segments[0] == 'tree' &&
      segments[1].isNotEmpty &&
      segments[2] == 'document' &&
      segments[3].isNotEmpty;
}
