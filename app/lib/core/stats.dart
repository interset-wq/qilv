/// Parsed local listening statistics returned by the Go core.
class ListeningStats {
  const ListeningStats({
    required this.totalDurationMs,
    required this.totalPlays,
    required this.trackCount,
    required this.artistCount,
    required this.activeDays,
    required this.currentStreak,
    required this.longestStreak,
    required this.todayDurationMs,
    required this.topTracks,
    required this.topArtists,
    required this.hours,
    required this.platforms,
    required this.weekly,
    required this.daily,
  });

  final int totalDurationMs;
  final int totalPlays;
  final int trackCount;
  final int artistCount;
  final int activeDays;
  final int currentStreak;
  final int longestStreak;
  final int todayDurationMs;
  final List<ListeningTrackStat> topTracks;
  final List<ListeningArtistStat> topArtists;
  final List<ListeningHourStat> hours;
  final List<ListeningPlatformStat> platforms;
  final ListeningWeeklyRecap weekly;
  final List<ListeningDayStat> daily;

  factory ListeningStats.fromJson(Map<String, dynamic> json) {
    return ListeningStats(
      totalDurationMs: _int(json['totalDurationMs']),
      totalPlays: _int(json['totalPlays']),
      trackCount: _int(json['trackCount']),
      artistCount: _int(json['artistCount']),
      activeDays: _int(json['activeDays']),
      currentStreak: _int(json['currentStreak']),
      longestStreak: _int(json['longestStreak']),
      todayDurationMs: _int(json['todayDurationMs']),
      topTracks: _maps(json['topTracks'])
          .map(ListeningTrackStat.fromJson)
          .toList(growable: false),
      topArtists: _maps(json['topArtists'])
          .map(ListeningArtistStat.fromJson)
          .toList(growable: false),
      hours: _hours(json['hours']),
      platforms: _maps(json['platforms'])
          .map(ListeningPlatformStat.fromJson)
          .toList(growable: false),
      weekly: ListeningWeeklyRecap.fromJson(
        json['weekly'] is Map
            ? Map<String, dynamic>.from(json['weekly'] as Map)
            : const {},
      ),
      daily: _maps(json['daily'])
          .map(ListeningDayStat.fromJson)
          .toList(growable: false),
    );
  }
}

class ListeningTrackStat {
  const ListeningTrackStat({
    required this.trackKey,
    required this.title,
    required this.artist,
    required this.album,
    required this.source,
    required this.listenedMs,
    required this.playCount,
    required this.lastPlayedAt,
  });

  final String trackKey;
  final String title;
  final String artist;
  final String album;
  final String source;
  final int listenedMs;
  final int playCount;
  final DateTime? lastPlayedAt;

  factory ListeningTrackStat.fromJson(Map<String, dynamic> json) {
    return ListeningTrackStat(
      trackKey: _string(json['trackKey']),
      title: _string(json['title']),
      artist: _string(json['artist']),
      album: _string(json['album']),
      source: _string(json['source']),
      listenedMs: _int(json['listenedMs']),
      playCount: _int(json['playCount']),
      lastPlayedAt: _time(json['lastPlayedAt']),
    );
  }
}

class ListeningArtistStat {
  const ListeningArtistStat({
    required this.artist,
    required this.listenedMs,
    required this.playCount,
    required this.trackCount,
  });

  final String artist;
  final int listenedMs;
  final int playCount;
  final int trackCount;

  factory ListeningArtistStat.fromJson(Map<String, dynamic> json) {
    return ListeningArtistStat(
      artist: _string(json['artist']),
      listenedMs: _int(json['listenedMs']),
      playCount: _int(json['playCount']),
      trackCount: _int(json['trackCount']),
    );
  }
}

class ListeningHourStat {
  const ListeningHourStat({
    required this.hour,
    required this.listenedMs,
    required this.playCount,
  });

  final int hour;
  final int listenedMs;
  final int playCount;

  factory ListeningHourStat.fromJson(Map<String, dynamic> json) {
    return ListeningHourStat(
      hour: _int(json['hour']),
      listenedMs: _int(json['listenedMs']),
      playCount: _int(json['playCount']),
    );
  }
}

class ListeningPlatformStat {
  const ListeningPlatformStat({
    required this.source,
    required this.listenedMs,
    required this.playCount,
  });

  final String source;
  final int listenedMs;
  final int playCount;

  factory ListeningPlatformStat.fromJson(Map<String, dynamic> json) {
    return ListeningPlatformStat(
      source: _string(json['source']),
      listenedMs: _int(json['listenedMs']),
      playCount: _int(json['playCount']),
    );
  }
}

class ListeningDayStat {
  const ListeningDayStat({
    required this.date,
    required this.listenedMs,
    required this.playCount,
  });

  final String date;
  final int listenedMs;
  final int playCount;

  factory ListeningDayStat.fromJson(Map<String, dynamic> json) {
    return ListeningDayStat(
      date: _string(json['date']),
      listenedMs: _int(json['listenedMs']),
      playCount: _int(json['playCount']),
    );
  }
}

class ListeningWeeklyRecap {
  const ListeningWeeklyRecap({
    required this.startDate,
    required this.endDate,
    required this.totalDurationMs,
    required this.playCount,
    required this.activeDays,
    required this.topTrack,
    required this.topArtist,
    required this.days,
  });

  final String startDate;
  final String endDate;
  final int totalDurationMs;
  final int playCount;
  final int activeDays;
  final ListeningTrackStat? topTrack;
  final ListeningArtistStat? topArtist;
  final List<ListeningDayStat> days;

  factory ListeningWeeklyRecap.fromJson(Map<String, dynamic> json) {
    return ListeningWeeklyRecap(
      startDate: _string(json['startDate']),
      endDate: _string(json['endDate']),
      totalDurationMs: _int(json['totalDurationMs']),
      playCount: _int(json['playCount']),
      activeDays: _int(json['activeDays']),
      topTrack: json['topTrack'] is Map
          ? ListeningTrackStat.fromJson(
              Map<String, dynamic>.from(json['topTrack'] as Map),
            )
          : null,
      topArtist: json['topArtist'] is Map
          ? ListeningArtistStat.fromJson(
              Map<String, dynamic>.from(json['topArtist'] as Map),
            )
          : null,
      days: _maps(json['days'])
          .map(ListeningDayStat.fromJson)
          .toList(growable: false),
    );
  }
}

class ListeningTrackDetail {
  const ListeningTrackDetail({
    required this.trackKey,
    required this.title,
    required this.artist,
    required this.album,
    required this.source,
    required this.totalDurationMs,
    required this.playCount,
    required this.firstPlayedAt,
    required this.lastPlayedAt,
    required this.daily,
    required this.hours,
  });

  final String trackKey;
  final String title;
  final String artist;
  final String album;
  final String source;
  final int totalDurationMs;
  final int playCount;
  final DateTime? firstPlayedAt;
  final DateTime? lastPlayedAt;
  final List<ListeningDayStat> daily;
  final List<ListeningHourStat> hours;

  factory ListeningTrackDetail.fromJson(Map<String, dynamic> json) {
    return ListeningTrackDetail(
      trackKey: _string(json['trackKey']),
      title: _string(json['title']),
      artist: _string(json['artist']),
      album: _string(json['album']),
      source: _string(json['source']),
      totalDurationMs: _int(json['totalDurationMs']),
      playCount: _int(json['playCount']),
      firstPlayedAt: _time(json['firstPlayedAt']),
      lastPlayedAt: _time(json['lastPlayedAt']),
      daily: _maps(json['daily'])
          .map(ListeningDayStat.fromJson)
          .toList(growable: false),
      hours: _hours(json['hours']),
    );
  }
}

String formatListenDuration(int milliseconds) {
  final totalSeconds = (milliseconds / 1000).round();
  if (totalSeconds <= 0) return '0 分钟';
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  if (hours > 0) {
    return minutes > 0 ? '$hours 小时 $minutes 分钟' : '$hours 小时';
  }
  if (minutes > 0) return '$minutes 分钟';
  return '$totalSeconds 秒';
}

String formatListenDate(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  return '${local.year}/${local.month}/${local.day}';
}

String formatListenDateTime(DateTime? value) {
  if (value == null) return '-';
  final local = value.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year}/${local.month}/${local.day} $hour:$minute';
}

String formatListenDayLabel(String date) {
  final parts = date.split('-');
  if (parts.length != 3) return date;
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (month == null || day == null) return date;
  return '$month月$day日';
}

int _int(Object? value) => (value as num?)?.toInt() ?? 0;

String _string(Object? value) => value == null ? '' : '$value';

DateTime? _time(Object? value) {
  final raw = _string(value).trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

List<Map<String, dynamic>> _maps(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

List<ListeningHourStat> _hours(Object? value) {
  final parsed = _maps(value).map(ListeningHourStat.fromJson).toList();
  if (parsed.length >= 24) return parsed.sublist(0, 24);
  final byHour = {for (final item in parsed) item.hour: item};
  return [
    for (var hour = 0; hour < 24; hour++)
      byHour[hour] ??
          ListeningHourStat(hour: hour, listenedMs: 0, playCount: 0),
  ];
}
