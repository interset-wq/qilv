import 'models.dart';

/// One persisted recently played track with snapshot metadata.
class PlayHistoryEntry {
  const PlayHistoryEntry({
    required this.trackKey,
    required this.track,
    required this.playCount,
    required this.lastPlayedAt,
  });

  final String trackKey;
  final LocalTrack track;
  final int playCount;
  final DateTime? lastPlayedAt;

  factory PlayHistoryEntry.fromJson(Map<String, dynamic> json) {
    final rawTrack = json['track'];
    final played = DateTime.tryParse('${json['lastPlayedAt'] ?? ''}');
    return PlayHistoryEntry(
      trackKey: '${json['trackKey'] ?? ''}',
      track: LocalTrack.fromJson(
        rawTrack is Map ? Map<String, dynamic>.from(rawTrack) : const {},
      ),
      playCount: (json['playCount'] as num?)?.toInt() ?? 0,
      lastPlayedAt: played?.toLocal(),
    );
  }

  /// Short relative label used by the recently played list.
  String get playedLabel {
    final at = lastPlayedAt;
    if (at == null) return '';
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    if (diff.inDays == 1) return '昨天';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${at.month}/${at.day}';
  }
}

extension LocalTrackFavoriteCopy on LocalTrack {
  LocalTrack withFavorite(bool value) => LocalTrack(
    path: path,
    title: title,
    artist: artist,
    album: album,
    format: format,
    size: size,
    duration: duration,
    favorite: value,
    cover: cover,
    remoteSource: remoteSource,
    remoteId: remoteId,
    remoteQuality: remoteQuality,
    remotePayload: remotePayload,
  );
}
