class LocalTrack {
  const LocalTrack({
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    required this.format,
    required this.size,
    required this.duration,
    required this.favorite,
  });

  final String path;
  final String title;
  final String artist;
  final String album;
  final String format;
  final int size;
  final int duration;
  final bool favorite;

  String get filename => path.split(RegExp(r'[/\\]')).last;

  String get subtitle =>
      [if (artist.isNotEmpty) artist, if (album.isNotEmpty) album].join(' · ');

  String get durationLabel {
    if (duration <= 0) return '—:—';
    final minutes = duration ~/ 60;
    final seconds = duration % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  String get sizeLabel {
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(0)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory LocalTrack.fromJson(Map<String, dynamic> json) => LocalTrack(
    path: '${json['path'] ?? ''}',
    title: '${json['title'] ?? ''}',
    artist: '${json['artist'] ?? ''}',
    album: '${json['album'] ?? ''}',
    format: '${json['format'] ?? ''}',
    size: (json['size'] as num?)?.toInt() ?? 0,
    duration: (json['duration'] as num?)?.toInt() ?? 0,
    favorite: json['favorite'] == true,
  );

  Map<String, dynamic> toJson() => {
    'path': path,
    'title': title,
    'artist': artist,
    'album': album,
    'format': format,
    'size': size,
    'duration': duration,
    'favorite': favorite,
  };
}

class LibraryRoot {
  const LibraryRoot({required this.path});

  final String path;

  factory LibraryRoot.fromJson(Map<String, dynamic> json) =>
      LibraryRoot(path: '${json['path'] ?? ''}');
}

class PlaylistInfo {
  const PlaylistInfo({
    required this.id,
    required this.name,
    required this.trackCount,
  });

  final int id;
  final String name;
  final int trackCount;

  factory PlaylistInfo.fromJson(Map<String, dynamic> json) => PlaylistInfo(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: '${json['name'] ?? ''}',
    trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
  );
}

class MusicSource {
  const MusicSource({
    required this.id,
    required this.name,
    required this.search,
  });

  final String id;
  final String name;
  final bool search;

  factory MusicSource.fromJson(Map<String, dynamic> json) => MusicSource(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    search: json['search'] == true,
  );
}

class RemoteTrack {
  const RemoteTrack({
    required this.id,
    required this.name,
    required this.artist,
    required this.album,
    required this.source,
    required this.duration,
  });

  final String id;
  final String name;
  final String artist;
  final String album;
  final String source;
  final int duration;

  factory RemoteTrack.fromJson(
    Map<String, dynamic> json, {
    required String fallbackSource,
  }) => RemoteTrack(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? '未知曲目'}',
    artist: '${json['artist'] ?? ''}',
    album: '${json['album'] ?? ''}',
    source: '${json['source'] ?? fallbackSource}',
    duration: (json['duration'] as num?)?.toInt() ?? 0,
  );
}

class PlaybackCacheInfo {
  const PlaybackCacheInfo({
    required this.bytes,
    required this.count,
    required this.limit,
  });

  const PlaybackCacheInfo.empty() : bytes = 0, count = 0, limit = 0;

  final int bytes;
  final int count;
  final int limit;

  String get sizeLabel {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get limitLabel => '${(limit / (1024 * 1024)).toStringAsFixed(0)} MB';

  factory PlaybackCacheInfo.fromJson(Map<String, dynamic> json) =>
      PlaybackCacheInfo(
        bytes: (json['bytes'] as num?)?.toInt() ?? 0,
        count: (json['count'] as num?)?.toInt() ?? 0,
        limit: (json['limit'] as num?)?.toInt() ?? 0,
      );
}

class AssistantMessage {
  const AssistantMessage({required this.role, required this.content});

  final String role;
  final String content;

  Map<String, String> toJson() => {'role': role, 'content': content};
}
