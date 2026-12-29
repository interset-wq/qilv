class RemoteTrack {
  const RemoteTrack({
    required this.id,
    required this.name,
    required this.artist,
    required this.album,
    required this.source,
    required this.duration,
    this.ext = '',
    this.cover = '',
    this.link = '',
    this.isVip = false,
    this.raw = const {},
  });

  final String id;
  final String name;
  final String artist;
  final String album;
  final String source;
  final int duration;
  final String ext;
  final String cover;
  final String link;
  final bool isVip;

  /// Complete provider song JSON (including provider-specific `extra`) so no
  /// provider metadata is silently dropped when requesting a stream/download.
  final Map<String, dynamic> raw;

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
    ext: '${json['ext'] ?? ''}',
    cover: '${json['cover'] ?? ''}',
    link: '${json['link'] ?? ''}',
    isVip: json['is_vip'] == true,
    raw: Map<String, dynamic>.from(json),
  );

  Map<String, dynamic> toJson() => {
    ...raw,
    'id': id,
    'name': name,
    'artist': artist,
    'album': album,
    'source': source,
    'duration': duration,
  };
}
