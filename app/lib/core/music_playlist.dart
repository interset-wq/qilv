import 'models.dart';

/// The origin and behavior family of a playlist-like collection.
enum PlaylistKind {
  local,
  queue,
  favorites,
  recent,
  allTracks,
  remotePlaylist,
  album,
  chart,
  artist,
  search,
}

extension PlaylistKindInfo on PlaylistKind {
  String get label => switch (this) {
    PlaylistKind.local => '本地歌单',
    PlaylistKind.queue => '播放队列',
    PlaylistKind.favorites => '收藏',
    PlaylistKind.recent => '最近播放',
    PlaylistKind.allTracks => '全部歌曲',
    PlaylistKind.remotePlaylist => '在线歌单',
    PlaylistKind.album => '专辑',
    PlaylistKind.chart => '榜单',
    PlaylistKind.artist => '歌手',
    PlaylistKind.search => '搜索',
  };

  bool get isLocal => switch (this) {
    PlaylistKind.local ||
    PlaylistKind.queue ||
    PlaylistKind.favorites ||
    PlaylistKind.recent ||
    PlaylistKind.allTracks => true,
    _ => false,
  };

  bool get isRemoteCollection => switch (this) {
    PlaylistKind.remotePlaylist ||
    PlaylistKind.album ||
    PlaylistKind.chart ||
    PlaylistKind.artist ||
    PlaylistKind.search => true,
    _ => false,
  };
}

/// Describes how a non-persistent playlist is resolved or refreshed.
class PlaylistSourceRef {
  const PlaylistSourceRef({
    this.sourceId = '',
    this.collectionId = '',
    this.query = '',
    this.album = false,
    this.sourceIds = const [],
  });

  final String sourceId;
  final String collectionId;
  final String query;
  final bool album;
  final List<String> sourceIds;

  bool get hasCollection => sourceId.isNotEmpty && collectionId.isNotEmpty;

  bool get hasQuery => query.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    if (sourceId.isNotEmpty) 'sourceId': sourceId,
    if (collectionId.isNotEmpty) 'collectionId': collectionId,
    if (query.isNotEmpty) 'query': query,
    if (album) 'album': true,
    if (sourceIds.isNotEmpty) 'sourceIds': sourceIds,
  };

  factory PlaylistSourceRef.fromJson(Map<String, dynamic> json) =>
      PlaylistSourceRef(
        sourceId: '${json['sourceId'] ?? ''}',
        collectionId: '${json['collectionId'] ?? ''}',
        query: '${json['query'] ?? ''}',
        album: json['album'] == true,
        sourceIds: json['sourceIds'] is List
            ? (json['sourceIds'] as List).map((value) => '$value').toList()
            : const [],
      );
}

/// Actions and persistence guarantees advertised by one playlist.
class PlaylistCapabilities {
  const PlaylistCapabilities({
    this.canPlay = true,
    this.canShuffle = true,
    this.canEdit = false,
    this.canRefresh = false,
    this.canImport = false,
    this.canDownload = false,
    this.canEnqueue = true,
    this.persistent = false,
  });

  final bool canPlay;
  final bool canShuffle;
  final bool canEdit;
  final bool canRefresh;
  final bool canImport;
  final bool canDownload;
  final bool canEnqueue;
  final bool persistent;

  static PlaylistCapabilities forKind(PlaylistKind kind) => switch (kind) {
    PlaylistKind.local => const PlaylistCapabilities(
      canEdit: true,
      canRefresh: true,
      persistent: true,
    ),
    PlaylistKind.queue => const PlaylistCapabilities(
      canEdit: true,
      canEnqueue: false,
    ),
    PlaylistKind.favorites ||
    PlaylistKind.recent ||
    PlaylistKind.allTracks => const PlaylistCapabilities(canRefresh: true),
    PlaylistKind.remotePlaylist ||
    PlaylistKind.album ||
    PlaylistKind.chart => const PlaylistCapabilities(
      canRefresh: true,
      canImport: true,
      canDownload: true,
    ),
    PlaylistKind.artist => const PlaylistCapabilities(
      canRefresh: true,
      canImport: true,
      canDownload: true,
    ),
    PlaylistKind.search => const PlaylistCapabilities(
      canRefresh: true,
      canImport: true,
      canDownload: true,
    ),
  };
}

/// One ordered entry in a playlist.
class PlaylistItem {
  const PlaylistItem({required this.position, required this.track});

  final int position;
  final LocalTrack track;

  Map<String, dynamic> toJson() => {
    'position': position,
    'track': track.toJson(),
  };

  factory PlaylistItem.fromJson(Map<String, dynamic> json) => PlaylistItem(
    position: (json['position'] as num?)?.toInt() ?? 0,
    track: LocalTrack.fromJson(
      json['track'] is Map
          ? Map<String, dynamic>.from(json['track'] as Map)
          : const {},
    ),
  );
}

/// Unified playlist aggregate used for local playlists, the queue, provider
/// collections, charts, albums, artist pages, and transient search results.
class MusicPlaylist {
  const MusicPlaylist({
    required this.id,
    required this.title,
    required this.kind,
    this.description = '',
    this.coverUrl = '',
    this.creator = '',
    this.sourceId = '',
    this.link = '',
    this.trackCount = 0,
    this.playCount = 0,
    this.updateFrequency = '',
    this.extra = const {},
    this.tracks = const [],
    this.sourceRef = const PlaylistSourceRef(),
    this.seedTrack,
    this.loaded = true,
    this.capabilitiesOverride,
  });

  final String id;
  final String title;
  final PlaylistKind kind;
  final String description;
  final String coverUrl;
  final String creator;
  final String sourceId;
  final String link;
  final int trackCount;
  final int playCount;
  final String updateFrequency;
  final Map<String, String> extra;
  final List<LocalTrack> tracks;
  final PlaylistSourceRef sourceRef;
  final LocalTrack? seedTrack;
  final bool loaded;
  final PlaylistCapabilities? capabilitiesOverride;

  PlaylistCapabilities get capabilities =>
      capabilitiesOverride ?? PlaylistCapabilities.forKind(kind);

  List<PlaylistItem> get items => [
    for (var index = 0; index < tracks.length; index++)
      PlaylistItem(position: index, track: tracks[index]),
  ];

  int get effectiveTrackCount =>
      tracks.isNotEmpty ? tracks.length : (trackCount > 0 ? trackCount : 0);

  bool get isEmpty => loaded && tracks.isEmpty;

  Duration get totalDuration => tracks.fold(
    Duration.zero,
    (total, track) => total + Duration(seconds: track.duration),
  );

  MusicPlaylist copyWith({
    String? id,
    String? title,
    PlaylistKind? kind,
    String? description,
    String? coverUrl,
    String? creator,
    String? sourceId,
    String? link,
    int? trackCount,
    int? playCount,
    String? updateFrequency,
    Map<String, String>? extra,
    List<LocalTrack>? tracks,
    PlaylistSourceRef? sourceRef,
    LocalTrack? seedTrack,
    bool? loaded,
    PlaylistCapabilities? capabilities,
  }) => MusicPlaylist(
    id: id ?? this.id,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    description: description ?? this.description,
    coverUrl: coverUrl ?? this.coverUrl,
    creator: creator ?? this.creator,
    sourceId: sourceId ?? this.sourceId,
    link: link ?? this.link,
    trackCount: trackCount ?? this.trackCount,
    playCount: playCount ?? this.playCount,
    updateFrequency: updateFrequency ?? this.updateFrequency,
    extra: extra ?? this.extra,
    tracks: tracks ?? this.tracks,
    sourceRef: sourceRef ?? this.sourceRef,
    seedTrack: seedTrack ?? this.seedTrack,
    loaded: loaded ?? this.loaded,
    capabilitiesOverride: capabilities ?? capabilitiesOverride,
  );

  factory MusicPlaylist.local(
    PlaylistInfo playlist, {
    List<LocalTrack> tracks = const [],
    bool? loaded,
  }) => MusicPlaylist(
    id: 'local:${playlist.id}',
    title: playlist.name.trim().isEmpty ? '未命名歌单' : playlist.name.trim(),
    kind: PlaylistKind.local,
    trackCount: playlist.trackCount,
    tracks: tracks,
    loaded: loaded ?? (tracks.isNotEmpty || playlist.trackCount == 0),
    sourceRef: PlaylistSourceRef(collectionId: '${playlist.id}'),
  );

  factory MusicPlaylist.queue(List<LocalTrack> tracks) => MusicPlaylist(
    id: 'queue',
    title: '播放队列',
    kind: PlaylistKind.queue,
    trackCount: tracks.length,
    tracks: List.unmodifiable(tracks),
    capabilitiesOverride: const PlaylistCapabilities(
      canEdit: true,
      canEnqueue: false,
    ),
  );

  factory MusicPlaylist.favorites(List<LocalTrack> tracks) => MusicPlaylist(
    id: 'system:favorites',
    title: '收藏',
    kind: PlaylistKind.favorites,
    trackCount: tracks.length,
    tracks: List.unmodifiable(tracks),
  );

  factory MusicPlaylist.recent(List<LocalTrack> tracks) => MusicPlaylist(
    id: 'system:recent',
    title: '最近播放',
    kind: PlaylistKind.recent,
    trackCount: tracks.length,
    tracks: List.unmodifiable(tracks),
  );

  factory MusicPlaylist.allTracks(List<LocalTrack> tracks) => MusicPlaylist(
    id: 'system:all-tracks',
    title: '全部歌曲',
    kind: PlaylistKind.allTracks,
    trackCount: tracks.length,
    tracks: List.unmodifiable(tracks),
  );

  factory MusicPlaylist.fromRemotePlaylist(
    RemotePlaylist playlist, {
    String sourceId = '',
    bool album = false,
  }) {
    final source = sourceId.trim().isNotEmpty
        ? sourceId.trim()
        : playlist.source.trim();
    final kind = album ? PlaylistKind.album : PlaylistKind.remotePlaylist;
    return MusicPlaylist(
      id: '${source.isEmpty ? 'remote' : source}:${kind.name}:${playlist.id}',
      title: playlist.name.trim().isEmpty
          ? (album ? '未命名专辑' : '未命名歌单')
          : playlist.name.trim(),
      kind: kind,
      description: playlist.description,
      coverUrl: playlist.cover,
      creator: playlist.creator,
      sourceId: source,
      link: playlist.link,
      trackCount: playlist.trackCount,
      playCount: playlist.playCount,
      extra: playlist.extra,
      loaded: false,
      sourceRef: PlaylistSourceRef(
        sourceId: source,
        collectionId: playlist.id,
        album: album,
      ),
    );
  }

  factory MusicPlaylist.fromTopList(
    RemoteTopList topList, {
    String sourceId = '',
  }) {
    final source = sourceId.trim().isNotEmpty
        ? sourceId.trim()
        : topList.source.trim();
    return MusicPlaylist(
      id: '${source.isEmpty ? 'remote' : source}:chart:${topList.id}',
      title: topList.name.trim().isEmpty ? '未命名榜单' : topList.name.trim(),
      kind: PlaylistKind.chart,
      description: topList.description,
      coverUrl: topList.cover,
      sourceId: source,
      link: topList.link,
      trackCount: topList.trackCount,
      playCount: topList.playCount,
      updateFrequency: topList.updateFrequency,
      extra: topList.extra,
      loaded: false,
      sourceRef: PlaylistSourceRef(sourceId: source, collectionId: topList.id),
    );
  }

  factory MusicPlaylist.artist(String artist, {LocalTrack? seedTrack}) {
    final name = artist.trim();
    return MusicPlaylist(
      id: 'artist:${_slug(name)}',
      title: name.isEmpty ? '未知歌手' : name,
      kind: PlaylistKind.artist,
      description: '',
      sourceId: seedTrack?.remoteSource ?? '',
      coverUrl: _seedCover(seedTrack),
      seedTrack: seedTrack,
      loaded: false,
      sourceRef: PlaylistSourceRef(
        sourceId: seedTrack?.remoteSource ?? '',
        query: name,
      ),
    );
  }

  factory MusicPlaylist.album(String album, {LocalTrack? seedTrack}) {
    final name = album.trim();
    return MusicPlaylist(
      id: 'album:${_slug(name)}',
      title: name.isEmpty ? '未知专辑' : name,
      kind: PlaylistKind.album,
      description: '',
      sourceId: seedTrack?.remoteSource ?? '',
      coverUrl: _seedCover(seedTrack),
      seedTrack: seedTrack,
      loaded: false,
      sourceRef: PlaylistSourceRef(
        sourceId: seedTrack?.remoteSource ?? '',
        query: name,
        album: true,
      ),
    );
  }

  factory MusicPlaylist.songSearch(String title, {LocalTrack? seedTrack}) {
    final name = title.trim();
    return MusicPlaylist(
      id: 'song-search:${_slug(name)}',
      title: name.isEmpty ? '未命名歌曲' : name,
      kind: PlaylistKind.search,
      description: '',
      sourceId: seedTrack?.remoteSource ?? '',
      coverUrl: _seedCover(seedTrack),
      seedTrack: seedTrack,
      loaded: false,
      sourceRef: PlaylistSourceRef(
        sourceId: seedTrack?.remoteSource ?? '',
        query: name,
      ),
    );
  }

  factory MusicPlaylist.search(
    String query, {
    List<String> sourceIds = const [],
    List<LocalTrack> tracks = const [],
  }) {
    final trimmed = query.trim();
    return MusicPlaylist(
      id: 'search:${_slug(trimmed)}',
      title: trimmed.isEmpty ? '搜索' : trimmed,
      kind: PlaylistKind.search,
      trackCount: tracks.length,
      tracks: tracks,
      loaded: tracks.isNotEmpty,
      sourceRef: PlaylistSourceRef(
        query: trimmed,
        sourceIds: List.unmodifiable(sourceIds),
      ),
    );
  }

  static String _slug(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');

  static String _seedCover(LocalTrack? seedTrack) {
    if (seedTrack == null) return '';
    if (seedTrack.cover.trim().isNotEmpty) return seedTrack.cover.trim();
    final raw = seedTrack.remotePayload;
    if (raw != null && raw['cover'] is String) {
      return (raw['cover'] as String).trim();
    }
    return '';
  }
}
