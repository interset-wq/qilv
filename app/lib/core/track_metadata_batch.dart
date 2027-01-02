import 'models.dart';

/// Optional metadata fields to apply to selected local library tracks.
/// Omitted fields stay unchanged; an explicit empty artist or album clears it.
class TrackMetadataPatch {
  const TrackMetadataPatch({this.title, this.artist, this.album});

  final String? title;
  final String? artist;
  final String? album;

  bool get isEmpty => title == null && artist == null && album == null;

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (artist != null) 'artist': artist,
    if (album != null) 'album': album,
  };
}

/// Result of updating one track during a batch metadata edit.
class TrackMetadataBatchItemResult {
  const TrackMetadataBatchItemResult({
    required this.path,
    required this.status,
    this.track,
    this.code = '',
    this.message = '',
  });

  final String path;
  final String status;
  final LocalTrack? track;
  final String code;
  final String message;

  bool get isUpdated => status == 'updated';

  bool get isFailed => !isUpdated;

  factory TrackMetadataBatchItemResult.fromJson(Map<String, dynamic> json) {
    final rawTrack = json['track'];
    return TrackMetadataBatchItemResult(
      path: '${json['path'] ?? ''}',
      status: '${json['status'] ?? ''}',
      track: rawTrack is Map
          ? LocalTrack.fromJson(Map<String, dynamic>.from(rawTrack))
          : null,
      code: '${json['code'] ?? ''}',
      message: '${json['message'] ?? ''}',
    );
  }
}

/// Aggregate response of a batch metadata edit request.
class TrackMetadataBatchSummary {
  const TrackMetadataBatchSummary({
    required this.updated,
    required this.failed,
    this.results = const [],
  });

  final int updated;
  final int failed;
  final List<TrackMetadataBatchItemResult> results;

  factory TrackMetadataBatchSummary.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return TrackMetadataBatchSummary(
      updated: (json['updated'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      results: rawResults is List
          ? [
              for (final item in rawResults)
                if (item is Map)
                  TrackMetadataBatchItemResult.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ]
          : const [],
    );
  }
}
