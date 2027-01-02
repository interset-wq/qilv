import 'description_text.dart';
import 'local_metadata.dart';
import 'remote_track.dart';
export 'remote_track.dart';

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
    this.cover = '',
    this.remoteSource = '',
    this.remoteId = '',
    this.remoteQuality = '',
    this.remotePayload,
  });

  final String path;
  final String title;
  final String artist;
  final String album;
  final String format;
  final int size;
  final int duration;
  final bool favorite;
  final String cover;
  final String remoteSource;
  final String remoteId;
  final String remoteQuality;
  final Map<String, dynamic>? remotePayload;

  bool get isRemote => remoteSource.isNotEmpty && remotePayload != null;

  LocalTrack withPath(String newPath) => LocalTrack(
    path: newPath,
    title: title,
    artist: artist,
    album: album,
    format: format,
    size: size,
    duration: duration,
    favorite: favorite,
    cover: cover,
    remoteSource: remoteSource,
    remoteId: remoteId,
    remoteQuality: remoteQuality,
    remotePayload: remotePayload,
  );

  /// Returns a copy with another provider quality. Remote quality switches
  /// must drop the previously resolved stream URL so it is resolved again.
  LocalTrack withRemoteQuality(String newQuality) => LocalTrack(
    path: isRemote ? '' : path,
    title: title,
    artist: artist,
    album: album,
    format: format,
    size: size,
    duration: duration,
    favorite: favorite,
    cover: cover,
    remoteSource: remoteSource,
    remoteId: remoteId,
    remoteQuality: newQuality,
    remotePayload: remotePayload,
  );

  String get filename {
    var name = path.replaceAll('\\', '/').split('/').last;
    name = decodeFilenameComponent(name);
    if (name.contains('/')) name = name.split('/').last;
    return name;
  }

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
    cover: '${json['cover'] ?? ''}',
    remoteSource: '${json['remoteSource'] ?? ''}',
    remoteId: '${json['remoteId'] ?? ''}',
    remoteQuality: '${json['remoteQuality'] ?? ''}',
    remotePayload: json['remotePayload'] is Map
        ? Map<String, dynamic>.from(json['remotePayload'] as Map)
        : null,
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
    if (cover.isNotEmpty) 'cover': cover,
    if (remoteSource.isNotEmpty) 'remoteSource': remoteSource,
    if (remoteId.isNotEmpty) 'remoteId': remoteId,
    if (remoteQuality.isNotEmpty) 'remoteQuality': remoteQuality,
    if (remotePayload != null) 'remotePayload': remotePayload,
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

enum SearchKind { song, playlist, album }

extension SearchKindLabels on SearchKind {
  String get label => switch (this) {
    SearchKind.song => '单曲',
    SearchKind.playlist => '歌单',
    SearchKind.album => '专辑',
  };

  String get endpointSegment => switch (this) {
    SearchKind.song => '',
    SearchKind.playlist => 'playlists',
    SearchKind.album => 'albums',
  };
}

class SourceCapability {
  const SourceCapability({
    required this.id,
    required this.name,
    required this.search,
    required this.metadata,
    required this.stream,
    required this.download,
    required this.lyrics,
    required this.login,
    required this.region,
    required this.rateLimit,
    required this.authorization,
    required this.notes,
    this.parseLink = false,
    this.searchAlbum = false,
    this.searchPlaylist = false,
    this.album = false,
    this.playlist = false,
    this.ranking = false,
    this.hotSongs = false,
    this.category = false,
    this.recommended = false,
    this.userPlaylist = false,
    this.qrLogin = false,
    this.accountStatus = false,
    this.previewOnly = false,
  });

  final String id;
  final String name;
  final bool search;
  final bool metadata;
  final bool stream;
  final bool download;
  final bool lyrics;
  final String login;
  final String region;
  final String rateLimit;
  final String authorization;
  final List<String> notes;
  final bool parseLink;
  final bool searchAlbum;
  final bool searchPlaylist;
  final bool album;
  final bool playlist;
  final bool ranking;
  final bool hotSongs;
  final bool category;
  final bool recommended;
  final bool userPlaylist;
  final bool qrLogin;
  final bool accountStatus;
  final bool previewOnly;

  factory SourceCapability.fromJson(
    Map<String, dynamic> json, {
    required String fallbackId,
    required String fallbackName,
    required bool fallbackSearch,
  }) {
    final rawNotes = json['notes'];
    return SourceCapability(
      id: '${json['id'] ?? fallbackId}',
      name: '${json['name'] ?? fallbackName}',
      search: json['search'] == true || fallbackSearch,
      metadata: json['metadata'] == true,
      stream: json['stream'] == true,
      download: json['download'] == true,
      lyrics: json['lyrics'] == true,
      parseLink: json['parseLink'] == true,
      searchAlbum: json['searchAlbum'] == true,
      searchPlaylist: json['searchPlaylist'] == true,
      album: json['album'] == true,
      playlist: json['playlist'] == true,
      ranking: json['ranking'] == true,
      hotSongs: json['hotSongs'] == true,
      category: json['category'] == true,
      recommended: json['recommended'] == true,
      userPlaylist: json['userPlaylist'] == true,
      qrLogin: json['qrLogin'] == true,
      accountStatus: json['accountStatus'] == true,
      previewOnly: json['previewOnly'] == true,
      login: '${json['login'] ?? 'none'}',
      region: '${json['region'] ?? ''}',
      rateLimit: '${json['rateLimit'] ?? ''}',
      authorization: '${json['authorization'] ?? ''}',
      notes: rawNotes is List
          ? rawNotes.map((note) => '$note').toList()
          : const [],
    );
  }

  bool supportsSearchKind(SearchKind kind) => switch (kind) {
    SearchKind.song => search,
    SearchKind.playlist => searchPlaylist,
    SearchKind.album => searchAlbum,
  };

  String get loginLabel => switch (login) {
    'cookie-required-for-stream' => '播放/下载需要 Cookie',
    'cookie-required' => '需要 Cookie',
    'cookie-optional' => 'Cookie 可选',
    'none' => '无需登录',
    _ => login,
  };
}

class SourceStatus {
  const SourceStatus({
    required this.state,
    required this.lastError,
    required this.checkedAt,
    this.cooldownUntil = '',
  });

  const SourceStatus.unknown()
    : state = 'unknown',
      lastError = '',
      checkedAt = '',
      cooldownUntil = '';

  final String state;
  final String lastError;
  final String checkedAt;
  final String cooldownUntil;

  String get label => switch (state) {
    'online' => '可用',
    'offline' => '不可用',
    'cooldown' => '冷却中',
    _ => '未检测',
  };

  factory SourceStatus.fromJson(Map<String, dynamic> json) => SourceStatus(
    state: '${json['state'] ?? 'unknown'}',
    lastError: '${json['lastError'] ?? ''}',
    checkedAt: '${json['checkedAt'] ?? ''}',
    cooldownUntil: '${json['cooldownUntil'] ?? ''}',
  );
}

class MusicSource {
  const MusicSource({
    required this.id,
    required this.name,
    required this.search,
    this.capabilities,
    this.status = const SourceStatus.unknown(),
  });

  final String id;
  final String name;
  final bool search;
  final SourceCapability? capabilities;
  final SourceStatus status;

  bool supportsSearchKind(SearchKind kind) {
    final capability = capabilities;
    if (capability != null) return capability.supportsSearchKind(kind);
    return kind == SearchKind.song && search;
  }

  bool get supportsHotSongs => capabilities?.hotSongs ?? false;
  bool get supportsCategory => capabilities?.category ?? false;

  factory MusicSource.fromJson(Map<String, dynamic> json) {
    final id = '${json['id'] ?? ''}';
    final name = '${json['name'] ?? ''}';
    final search = json['search'] == true;
    final rawCapabilities = json['capabilities'];
    final rawStatus = json['status'];
    return MusicSource(
      id: id,
      name: name,
      search: search,
      capabilities: rawCapabilities is Map
          ? SourceCapability.fromJson(
              Map<String, dynamic>.from(rawCapabilities),
              fallbackId: id,
              fallbackName: name,
              fallbackSearch: search,
            )
          : SourceCapability(
              id: id,
              name: name,
              search: search,
              metadata: false,
              stream: false,
              download: false,
              lyrics: false,
              login: 'none',
              region: '',
              rateLimit: '',
              authorization: '',
              notes: const [],
            ),
      status: rawStatus is Map
          ? SourceStatus.fromJson(Map<String, dynamic>.from(rawStatus))
          : const SourceStatus.unknown(),
    );
  }
}

class OnlineState {
  const OnlineState({
    required this.enabled,
    required this.acceptedAt,
    required this.notice,
  });

  const OnlineState.disabled() : enabled = false, acceptedAt = '', notice = '';

  final bool enabled;
  final String acceptedAt;
  final String notice;

  factory OnlineState.fromJson(Map<String, dynamic> json) => OnlineState(
    enabled: json['enabled'] == true,
    acceptedAt: '${json['acceptedAt'] ?? ''}',
    notice: '${json['notice'] ?? ''}',
  );
}

class SourceCatalog {
  const SourceCatalog({required this.sources, required this.online});

  final List<MusicSource> sources;
  final OnlineState online;
}

class RemoteTopList {
  const RemoteTopList({
    required this.id,
    required this.name,
    this.source = '',
    this.cover = '',
    this.updateFrequency = '',
    this.description = '',
    this.trackCount = 0,
    this.playCount = 0,
    this.link = '',
    this.extra = const {},
    this.raw = const {},
  });

  final String id;
  final String name;
  final String source;
  final String cover;
  final String updateFrequency;
  final String description;
  final int trackCount;
  final int playCount;
  final String link;
  final Map<String, String> extra;
  final Map<String, dynamic> raw;

  /// Compatibility alias for callers that display the provider's update note.
  String get updateTime => updateFrequency;

  factory RemoteTopList.fromJson(Map<String, dynamic> json) => RemoteTopList(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    source: (json['source'] ?? '').toString(),
    cover: (json['cover'] ?? '').toString(),
    updateFrequency: (json['update_frequency'] ?? '').toString(),
    description: cleanProviderDescription(
      (json['description'] ?? '').toString(),
    ),
    trackCount: (json['track_count'] as num?)?.toInt() ?? 0,
    playCount: (json['play_count'] as num?)?.toInt() ?? 0,
    link: (json['link'] ?? '').toString(),
    extra: _stringMap(json['extra']),
    raw: Map<String, dynamic>.from(json),
  );
}

Map<String, String> _stringMap(dynamic value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries) '${entry.key}': '${entry.value ?? ''}',
  };
}

class RemotePlaylist {
  const RemotePlaylist({
    required this.id,
    required this.name,
    required this.source,
    this.cover = '',
    this.trackCount = 0,
    this.playCount = 0,
    this.creator = '',
    this.description = '',
    this.link = '',
    this.raw = const {},
  });

  factory RemotePlaylist.fromJson(Map<String, dynamic> json) => RemotePlaylist(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    source: (json['source'] ?? '').toString(),
    cover: (json['cover'] ?? '').toString(),
    trackCount: (json['track_count'] as num?)?.toInt() ?? 0,
    playCount: (json['play_count'] as num?)?.toInt() ?? 0,
    creator: (json['creator'] ?? '').toString(),
    description: cleanProviderDescription(
      (json['description'] ?? '').toString(),
    ),
    link: (json['link'] ?? '').toString(),
    raw: Map<String, dynamic>.from(json),
  );

  final String id;
  final String name;
  final String source;
  final String cover;
  final int trackCount;
  final int playCount;
  final String creator;
  final String description;
  final String link;

  /// Complete provider playlist/album JSON including provider-specific extra.
  final Map<String, dynamic> raw;

  Map<String, String> get extra => _stringMap(raw['extra']);
}

/// Result of resolving a shared provider link. Collection links preserve the
/// provider playlist/album metadata alongside the resolved songs.
class ParsedSourceLink {
  const ParsedSourceLink({
    required this.source,
    required this.kind,
    this.playlist,
    this.tracks = const [],
  });

  final String source;
  final String kind;
  final RemotePlaylist? playlist;
  final List<RemoteTrack> tracks;

  bool get isCollection =>
      playlist != null || kind == 'playlist' || kind == 'album';
  bool get isAlbum => kind == 'album';

  factory ParsedSourceLink.fromJson(
    Map<String, dynamic> json, {
    required List<RemoteTrack> tracks,
    String fallbackSource = '',
  }) {
    final playlistRaw = json['playlist'];
    final source = (json['source'] ?? fallbackSource).toString();
    RemotePlaylist? playlist;
    if (playlistRaw is Map) {
      final map = Map<String, dynamic>.from(playlistRaw);
      if (source.isNotEmpty && '${map['source'] ?? ''}'.isEmpty) {
        map['source'] = source;
      }
      playlist = RemotePlaylist.fromJson(map);
    }
    var kind = (json['kind'] ?? '').toString();
    if (kind.isEmpty) {
      kind = playlist != null
          ? (tracks.length == 1 && playlist.trackCount == 1
                ? 'album'
                : 'playlist')
          : 'song';
    }
    return ParsedSourceLink(
      source: source,
      kind: kind,
      playlist: playlist,
      tracks: tracks,
    );
  }
}

class PlaylistCategory {
  const PlaylistCategory({
    required this.id,
    required this.name,
    this.group = '',
    this.source = '',
    this.count = 0,
    this.hot = false,
    this.extra = const {},
    this.raw = const {},
  });

  factory PlaylistCategory.fromJson(Map<String, dynamic> json) =>
      PlaylistCategory(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        group: (json['group'] ?? '').toString(),
        source: (json['source'] ?? '').toString(),
        count: (json['count'] as num?)?.toInt() ?? 0,
        hot: json['hot'] == true,
        extra: _stringMap(json['extra']),
        raw: Map<String, dynamic>.from(json),
      );

  final String id;
  final String name;
  final String group;
  final String source;
  final int count;
  final bool hot;
  final Map<String, String> extra;
  final Map<String, dynamic> raw;
}

class QRLoginSession {
  const QRLoginSession({
    required this.source,
    required this.key,
    required this.url,
    this.imageUrl = '',
    this.state = '',
    this.expiresAt = 0,
  });

  factory QRLoginSession.fromJson(Map<String, dynamic> json) => QRLoginSession(
    source: '${json['source'] ?? ''}',
    key: '${json['key'] ?? ''}',
    url: '${json['url'] ?? ''}',
    imageUrl: '${json['image_url'] ?? ''}',
    state: '${json['state'] ?? ''}',
    expiresAt: (json['expires_at'] as num?)?.toInt() ?? 0,
  );

  final String source;
  final String key;
  final String url;
  final String imageUrl;
  final String state;
  final int expiresAt;
}

class QRLoginResult {
  const QRLoginResult({
    required this.source,
    required this.key,
    required this.status,
    this.message = '',
    this.cookie = '',
  });

  factory QRLoginResult.fromJson(Map<String, dynamic> json) => QRLoginResult(
    source: '${json['source'] ?? ''}',
    key: '${json['key'] ?? ''}',
    status: '${json['status'] ?? ''}',
    message: '${json['message'] ?? ''}',
    cookie: '${json['cookie'] ?? ''}',
  );

  final String source;
  final String key;
  final String status;
  final String message;
  final String cookie;

  bool get isSuccess => status == 'success';
  bool get isTerminal => status == 'expired' || status == 'failed';
}

class AccountStatus {
  const AccountStatus({
    required this.source,
    required this.hasCookie,
    required this.vip,
    required this.checked,
  });

  factory AccountStatus.fromJson(Map<String, dynamic> json) => AccountStatus(
    source: '${json['source'] ?? ''}',
    hasCookie: json['hasCookie'] == true,
    vip: json['vip'] == true,
    checked: json['checked'] == true,
  );

  final String source;
  final bool hasCookie;
  final bool vip;
  final bool checked;
}

class QualityOption {
  const QualityOption({
    required this.value,
    required this.label,
    required this.format,
    required this.bitrate,
    required this.vip,
  });

  final String value;
  final String label;
  final String format;
  final int bitrate;
  final bool vip;

  String get displayLabel {
    final parts = <String>[label.isEmpty ? value : label];
    if (format.isNotEmpty) parts.add(format.toUpperCase());
    if (bitrate > 0) parts.add('$bitrate kbps');
    if (vip) parts.add('VIP');
    return parts.join(' · ');
  }

  factory QualityOption.fromJson(Map<String, dynamic> json) => QualityOption(
    value: '${json['value'] ?? 'auto'}',
    label: '${json['label'] ?? ''}',
    format: '${json['format'] ?? ''}',
    bitrate: (json['bitrate'] as num?)?.toInt() ?? 0,
    vip: json['vip'] == true,
  );

  Map<String, dynamic> toJson() => {
    'value': value,
    'label': label,
    'format': format,
    'bitrate': bitrate,
    'vip': vip,
  };
}

class StreamInfo {
  const StreamInfo({
    required this.source,
    required this.songId,
    required this.quality,
    required this.format,
    required this.url,
    this.headers = const {},
  });

  final String source;
  final String songId;
  final String quality;
  final String format;
  final String url;
  final Map<String, String> headers;

  factory StreamInfo.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    return StreamInfo(
      source: '${json['source'] ?? ''}',
      songId: '${json['songId'] ?? ''}',
      quality: '${json['quality'] ?? ''}',
      format: '${json['format'] ?? ''}',
      url: '${json['url'] ?? ''}',
      headers: rawHeaders is Map
          ? {
              for (final entry in rawHeaders.entries)
                '${entry.key}': '${entry.value ?? ''}',
            }
          : const {},
    );
  }
}

class DownloadJob {
  const DownloadJob({
    required this.id,
    required this.source,
    required this.songId,
    required this.name,
    required this.artist,
    required this.album,
    required this.quality,
    required this.format,
    required this.status,
    required this.bytes,
    required this.total,
    required this.filePath,
    required this.checksum,
    required this.duplicate,
    required this.duplicateOf,
    required this.error,
    required this.errorCode,
    required this.resumable,
    this.targetFormat = '',
    this.metadataEmbedded = false,
  });

  final String id;
  final String source;
  final String songId;
  final String name;
  final String artist;
  final String album;
  final String quality;
  final String format;
  final String status;
  final int bytes;
  final int total;
  final String filePath;
  final String checksum;
  final bool duplicate;
  final String duplicateOf;
  final String error;
  final String errorCode;
  final bool resumable;
  final String targetFormat;
  final bool metadataEmbedded;

  bool get isActive => status == 'queued' || status == 'downloading';
  bool get isPaused => status == 'paused';
  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get canPlay => isCompleted && filePath.isNotEmpty;

  double get progress {
    if (isCompleted) return 1;
    if (total <= 0) return 0;
    final value = bytes / total;
    return value.clamp(0, 1).toDouble();
  }

  String get sizeLabel {
    String formatBytes(int value) {
      if (value < 1024) return '$value B';
      if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(0)} KB';
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    if (total > 0) return '${formatBytes(bytes)} / ${formatBytes(total)}';
    return formatBytes(bytes);
  }

  String get statusLabel => switch (status) {
    'queued' => '排队中',
    'downloading' =>
      total > 0 ? '下载中 ${(progress * 100).toStringAsFixed(0)}%' : '下载中',
    'paused' => '已暂停',
    'completed' => duplicate ? '已完成（已去重）' : '已完成',
    'failed' => '失败',
    _ => status,
  };

  factory DownloadJob.fromJson(Map<String, dynamic> json) => DownloadJob(
    id: '${json['id'] ?? ''}',
    source: '${json['source'] ?? ''}',
    songId: '${json['songId'] ?? ''}',
    name: '${json['name'] ?? ''}',
    artist: '${json['artist'] ?? ''}',
    album: '${json['album'] ?? ''}',
    quality: '${json['quality'] ?? ''}',
    format: '${json['format'] ?? ''}',
    status: '${json['status'] ?? ''}',
    bytes: (json['bytes'] as num?)?.toInt() ?? 0,
    total: (json['total'] as num?)?.toInt() ?? 0,
    filePath: '${json['filePath'] ?? ''}',
    checksum: '${json['checksum'] ?? ''}',
    duplicate: json['duplicate'] == true,
    duplicateOf: '${json['duplicateOf'] ?? ''}',
    error: '${json['error'] ?? ''}',
    errorCode: '${json['errorCode'] ?? ''}',
    resumable: json['resumable'] == true,
    targetFormat: '${json['targetFormat'] ?? ''}',
    metadataEmbedded: json['metadataEmbedded'] == true,
  );

  LocalTrack toLocalTrack() => LocalTrack(
    path: filePath,
    title: name,
    artist: artist,
    album: album,
    format: format,
    size: bytes,
    duration: 0,
    favorite: false,
  );
}

String onlineErrorText(String? code, [String? fallback]) {
  return switch (code) {
    'online_not_enabled' => '请先开启在线播放与下载，并同意使用说明。',
    'terms_not_accepted' => '需要先同意在线使用说明。',
    'login_required' => '该音源需要有效的登录 Cookie，请在「设置 → 音源与账号」中填写。',
    'region_restricted' => '该曲目在当前地区不可用。',
    'copyright_restricted' => '该曲目受版权限制，无法播放或下载。',
    'vip_required' => '该曲目或音质需要会员权益，当前账号不可用。',
    'provider_restricted' => '音源未返回可用流，可能需要登录、会员或受版权限制。',
    'quality_unavailable' => '当前账号或该曲目不提供所选音质。',
    'invalid_quality' => '该音源不支持所选音质。',
    'capability_unsupported' => '该音源不支持此操作。',
    'provider_unavailable' => '音源暂时不可用或请求超时，请稍后重试。',
    'download_not_active' => '下载当前不在进行中。',
    'download_not_paused' => '只有已暂停的下载可以继续。',
    'download_not_resumable' => '该下载无法继续，请重新创建下载。',
    'download_interrupted' => '应用重启导致下载中断，请重新创建下载。',
    'download_not_found' => '下载记录不存在。',
    'download_not_completed' => '只有已完成的下载可以导出。',
    'download_file_missing' => '下载文件已不存在，可能已被移除。',
    _ =>
      fallback != null && fallback.trim().isNotEmpty ? fallback : '操作失败，请稍后重试。',
  };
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

class AssistantEvent {
  const AssistantEvent({
    required this.type,
    this.delta = '',
    this.tool = '',
    this.status = '',
    this.summary = '',
    this.id = '',
    this.arguments = '',
    this.error = '',
  });

  final String type;
  final String delta;
  final String tool;
  final String status;
  final String summary;
  final String id;
  final String arguments;
  final String error;

  factory AssistantEvent.fromJson(Map<String, dynamic> json) => AssistantEvent(
    type: '${json['type'] ?? (json.containsKey('delta') ? 'delta' : '')}',
    delta: '${json['delta'] ?? ''}',
    tool: '${json['tool'] ?? ''}',
    status: '${json['status'] ?? ''}',
    summary: '${json['summary'] ?? ''}',
    id: '${json['id'] ?? ''}',
    arguments: '${json['arguments'] ?? ''}',
    error: '${json['error'] ?? ''}',
  );
}

class AssistantConfirmation {
  const AssistantConfirmation({
    required this.id,
    required this.tool,
    required this.arguments,
    required this.summary,
  });

  final String id;
  final String tool;
  final String arguments;
  final String summary;

  factory AssistantConfirmation.fromJson(Map<String, dynamic> json) =>
      AssistantConfirmation(
        id: '${json['id'] ?? ''}',
        tool: '${json['tool'] ?? ''}',
        arguments: '${json['arguments'] ?? ''}',
        summary: '${json['summary'] ?? ''}',
      );
}

class AssistantToolActivity {
  const AssistantToolActivity({
    required this.tool,
    required this.status,
    this.summary = '',
  });

  final String tool;
  final String status;
  final String summary;
}

class AssistantConfirmOutcome {
  const AssistantConfirmOutcome({
    required this.status,
    required this.tool,
    this.result = '',
  });

  final String status;
  final String tool;
  final String result;

  factory AssistantConfirmOutcome.fromJson(Map<String, dynamic> json) =>
      AssistantConfirmOutcome(
        status: '${json['status'] ?? ''}',
        tool: '${json['tool'] ?? ''}',
        result: '${json['result'] ?? ''}',
      );
}
