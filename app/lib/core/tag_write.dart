/// Result of writing library metadata into one local audio file.
class TagWriteItemResult {
  const TagWriteItemResult({
    required this.path,
    required this.status,
    this.code = '',
    this.message = '',
    this.size = 0,
    this.coverEmbedded = false,
  });

  final String path;
  final String status;
  final String code;
  final String message;
  final int size;
  final bool coverEmbedded;

  bool get isEmbedded => status == 'embedded';

  bool get isSkipped => status == 'skipped';

  bool get isFailed => !isEmbedded && !isSkipped;

  factory TagWriteItemResult.fromJson(Map<String, dynamic> json) =>
      TagWriteItemResult(
        path: '${json['path'] ?? ''}',
        status: '${json['status'] ?? ''}',
        code: '${json['code'] ?? ''}',
        message: '${json['message'] ?? ''}',
        size: (json['size'] as num?)?.toInt() ?? 0,
        coverEmbedded: json['coverEmbedded'] == true,
      );
}

/// Aggregate response of a batch tag-writing request.
class TagWriteSummary {
  const TagWriteSummary({
    required this.embedded,
    required this.skipped,
    required this.failed,
    this.results = const [],
  });

  final int embedded;
  final int skipped;
  final int failed;
  final List<TagWriteItemResult> results;

  factory TagWriteSummary.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return TagWriteSummary(
      embedded: (json['embedded'] as num?)?.toInt() ?? 0,
      skipped: (json['skipped'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      results: rawResults is List
          ? [
              for (final item in rawResults)
                if (item is Map)
                  TagWriteItemResult.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}
