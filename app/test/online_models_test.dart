import 'package:flutter_test/flutter_test.dart';

import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/download_export.dart';
import 'package:qilv/core/models.dart';

void main() {
  test('music source parses capabilities, status, and online state', () {
    final source = MusicSource.fromJson({
      'id': 'qq',
      'name': 'QQ 音乐',
      'search': true,
      'capabilities': {
        'id': 'qq',
        'name': 'QQ 音乐',
        'search': true,
        'metadata': true,
        'stream': true,
        'download': true,
        'lyrics': true,
        'login': 'cookie-required-for-stream',
        'region': 'region rules',
        'rateLimit': 'interactive only',
        'authorization': 'no DRM bypass',
        'notes': ['needs cookie'],
      },
      'status': {
        'state': 'offline',
        'lastError': 'timeout',
        'checkedAt': '2026-12-28T00:00:00Z',
      },
    });
    expect(source.capabilities?.stream, isTrue);
    expect(source.capabilities?.download, isTrue);
    expect(source.capabilities?.login, 'cookie-required-for-stream');
    expect(source.capabilities?.loginLabel, '播放/下载需要 Cookie');
    expect(source.capabilities?.notes, ['needs cookie']);
    expect(source.status.state, 'offline');
    expect(source.status.label, '不可用');

    final catalog = SourceCatalog(
      sources: [source],
      online: OnlineState.fromJson({
        'enabled': true,
        'acceptedAt': '2026-12-28T00:00:00Z',
        'notice': 'notice',
      }),
    );
    expect(catalog.online.enabled, isTrue);
    expect(catalog.online.notice, 'notice');
  });

  test('stream info parses provider playback headers', () {
    final info = StreamInfo.fromJson({
      'source': 'bilibili',
      'songId': 'BV1|1',
      'quality': 'auto',
      'format': 'm4a',
      'url': 'https://cdn.example/audio.m4s',
      'headers': {
        'Referer': 'https://www.bilibili.com/',
        'User-Agent': 'QILV-Test',
      },
    });
    expect(info.headers['Referer'], 'https://www.bilibili.com/');
    expect(info.headers['User-Agent'], 'QILV-Test');
    expect(StreamInfo.fromJson(const {}).headers, isEmpty);
  });

  test('remote track keeps full provider metadata when sent back', () {
    final track = RemoteTrack.fromJson({
      'id': 'hash-1',
      'name': 'Song',
      'artist': 'Artist',
      'album': 'Album',
      'source': 'kugou',
      'duration': 210,
      'ext': 'flac',
      'is_vip': true,
      'extra': {'hash': 'hash-1', 'sq_hash': 'sq-hash'},
      'cover': 'https://cover.example/a.jpg',
    }, fallbackSource: 'kugou');
    expect(track.isVip, isTrue);
    expect(track.ext, 'flac');
    final payload = track.toJson();
    expect(payload['extra'], {'hash': 'hash-1', 'sq_hash': 'sq-hash'});
    expect(payload['cover'], 'https://cover.example/a.jpg');
    expect(payload['source'], 'kugou');
  });

  test('download job parses progress, duplicate flag, and status label', () {
    final job = DownloadJob.fromJson({
      'id': 'job-1',
      'source': 'netease',
      'songId': 's1',
      'name': 'Track',
      'artist': 'Artist',
      'album': 'Album',
      'quality': 'high',
      'format': 'mp3',
      'status': 'downloading',
      'bytes': 512 * 1024,
      'total': 1024 * 1024,
      'resumable': true,
    });
    expect(job.isActive, isTrue);
    expect(job.progress, closeTo(0.5, 0.001));
    expect(job.sizeLabel, '512 KB / 1.0 MB');
    expect(job.statusLabel, '下载中 50%');

    final duplicate = DownloadJob.fromJson({
      'id': 'job-2',
      'source': 'mock',
      'songId': 's2',
      'name': 'Track',
      'artist': 'Artist',
      'album': '',
      'quality': 'high',
      'format': 'mp3',
      'status': 'completed',
      'bytes': 10,
      'total': 10,
      'filePath': '/tmp/a.mp3',
      'duplicate': true,
      'duplicateOf': 'job-1',
    });
    expect(duplicate.canPlay, isTrue);
    expect(duplicate.progress, 1);
    expect(duplicate.statusLabel, '已完成（已去重）');
    expect(downloadExportFileName(duplicate), 'Artist - Track.mp3');
    expect(downloadExportMimeType(duplicate), 'audio/mpeg');

    final published = DownloadJob.fromJson({
      'id': 'job-3',
      'source': 'mock',
      'songId': 's3',
      'name': 'Track',
      'artist': 'Artist',
      'album': 'Album',
      'quality': 'high',
      'format': 'mp3',
      'status': 'completed',
      'bytes': 10,
      'total': 10,
      'filePath':
          '/data/user/0/io.github.intersetwq.qilv/files/qilv/downloads/a.mp3',
      'publicUri': 'content://media/external/audio/media/7',
      'publicPath': '/storage/emulated/0/Music/qilv/Artist - Track.mp3',
    });
    expect(published.isPublished, isTrue);
    expect(published.canPlay, isTrue);
    expect(
      published.displayPath,
      '/storage/emulated/0/Music/qilv/Artist - Track.mp3',
    );
    expect(published.libraryPath, 'content://media/external/audio/media/7');
    expect(
      published.toLocalTrack().path,
      'content://media/external/audio/media/7',
    );
    expect(duplicate.toLocalTrack().path, '/tmp/a.mp3');

    final sanitized = DownloadJob.fromJson({
      'id': 'job-3',
      'source': 'mock',
      'songId': 's3',
      'name': 'A/B:C?',
      'artist': 'D*E',
      'format': '.FLAC',
      'status': 'completed',
    });
    expect(downloadExportFileName(sanitized), 'D_E - A_B_C_.flac');
    expect(downloadExportMimeType(sanitized), 'audio/flac');
  });

  test('provider error codes map to actionable messages', () {
    expect(
      const ApiException('raw', code: 'online_not_enabled').friendlyMessage,
      contains('开启在线播放与下载'),
    );
    expect(onlineErrorText('login_required'), contains('Cookie'));
    expect(onlineErrorText('region_restricted'), contains('地区'));
    expect(onlineErrorText('copyright_restricted'), contains('版权'));
    expect(onlineErrorText('provider_unavailable'), contains('暂时不可用'));
    expect(onlineErrorText('quality_unavailable'), contains('音质'));
    expect(onlineErrorText('provider_cooldown'), contains('冷却'));
    expect(onlineErrorText('source_not_found'), contains('音源'));
    expect(
      onlineErrorText('provider_error', 'raw provider detail'),
      contains('音源返回异常'),
    );
    expect(const ApiException('raw error').friendlyMessage, genericErrorText);
    expect(
      const ApiException('音源未返回可用的播放地址。').friendlyMessage,
      '音源未返回可用的播放地址。',
    );
    expect(
      friendlyError(StateError('socket exception'), fallback: '操作失败'),
      '操作失败',
    );
    expect(friendlyError('TimeoutException after 0:00:30'), contains('超时'));
  });

  test('qr login, account status, playlist models parse server payloads', () {
    final session = QRLoginSession.fromJson({
      'source': 'netease',
      'key': 'qr-key',
      'url': 'https://example.com/qr',
      'image_url': 'https://example.com/qr.png',
      'expires_at': 123,
    });
    expect(session.key, 'qr-key');
    expect(session.imageUrl, 'https://example.com/qr.png');
    expect(session.expiresAt, 123);

    final scanned = QRLoginResult.fromJson({
      'source': 'netease',
      'key': 'qr-key',
      'status': 'scanned',
      'message': 'waiting',
    });
    expect(scanned.isSuccess, isFalse);
    expect(scanned.isTerminal, isFalse);
    expect(scanned.cookie, isEmpty);

    final success = QRLoginResult.fromJson({
      'source': 'netease',
      'key': 'qr-key',
      'status': 'success',
      'cookie': 'MUSIC_U=abc',
    });
    expect(success.isSuccess, isTrue);
    expect(success.cookie, 'MUSIC_U=abc');

    final account = AccountStatus.fromJson({
      'source': 'kugou',
      'hasCookie': true,
      'vip': true,
      'checked': true,
    });
    expect(account.hasCookie, isTrue);
    expect(account.vip, isTrue);
    expect(account.checked, isTrue);

    final playlists = [
      RemotePlaylist.fromJson({
        'id': 'p1',
        'name': 'Mine',
        'source': 'kugou',
        'track_count': 12,
        'creator': 'me',
      }),
    ];
    expect(playlists.first.id, 'p1');
    expect(playlists.first.trackCount, 12);
  });

  test('local track round-trips remote queue metadata', () {
    final track = LocalTrack(
      path: 'https://stream.example/song.mp3',
      title: 'Remote Song',
      artist: 'Artist',
      album: 'Album',
      format: 'mp3',
      size: 0,
      duration: 180,
      favorite: false,
      remoteSource: 'kugou',
      remoteId: 'hash-1',
      remoteQuality: 'high',
      remotePayload: const {
        'id': 'hash-1',
        'extra': {'hash': 'hash-1'},
      },
    );
    expect(track.isRemote, isTrue);
    final restored = LocalTrack.fromJson(track.toJson());
    expect(restored.remoteSource, 'kugou');
    expect(restored.remoteId, 'hash-1');
    expect(restored.remoteQuality, 'high');
    expect(restored.remotePayload?['extra'], {'hash': 'hash-1'});
    final refreshed = restored.withPath('https://stream.example/fresh.mp3');
    expect(refreshed.path, 'https://stream.example/fresh.mp3');
    expect(refreshed.remoteId, 'hash-1');
  });

  test('source capability parses login-related flags', () {
    final capability = SourceCapability.fromJson(
      {
        'id': 'qq',
        'name': 'QQ',
        'search': true,
        'userPlaylist': true,
        'qrLogin': true,
        'accountStatus': true,
      },
      fallbackId: 'qq',
      fallbackName: 'QQ',
      fallbackSearch: true,
    );
    expect(capability.userPlaylist, isTrue);
    expect(capability.qrLogin, isTrue);
    expect(capability.accountStatus, isTrue);
  });

  test('source capability parses typed search and discovery flags', () {
    final capability = SourceCapability.fromJson(
      {
        'id': 'netease',
        'name': '网易云',
        'search': true,
        'parseLink': true,
        'searchAlbum': true,
        'searchPlaylist': true,
        'album': true,
        'playlist': true,
        'ranking': true,
        'hotSongs': true,
        'category': true,
        'recommended': true,
      },
      fallbackId: 'netease',
      fallbackName: '网易云',
      fallbackSearch: true,
    );
    expect(capability.parseLink, isTrue);
    expect(capability.searchAlbum, isTrue);
    expect(capability.searchPlaylist, isTrue);
    expect(capability.hotSongs, isTrue);
    expect(capability.recommended, isTrue);
    expect(capability.supportsSearchKind(SearchKind.song), isTrue);
    expect(capability.supportsSearchKind(SearchKind.playlist), isTrue);
    expect(capability.supportsSearchKind(SearchKind.album), isTrue);
    expect(SearchKind.song.endpointSegment, isEmpty);
    expect(SearchKind.playlist.endpointSegment, 'playlists');
    expect(SearchKind.album.endpointSegment, 'albums');
  });

  test('remote playlist preserves provider metadata', () {
    final playlist = RemotePlaylist.fromJson({
      'id': 'p1',
      'name': 'Mix',
      'source': 'kugou',
      'cover': 'https://cover.example/p.jpg',
      'track_count': 3,
      'extra': {'specialid': '42'},
    });
    expect(playlist.raw['extra'], {'specialid': '42'});
    expect(playlist.cover, 'https://cover.example/p.jpg');
    expect(playlist.extra, {'specialid': '42'});
  });

  test('top list, category, and parsed link keep full provider fields', () {
    final topList = RemoteTopList.fromJson({
      'id': 'rising',
      'name': '飙升榜',
      'source': 'netease',
      'cover': 'https://cover.example/top.jpg',
      'description': 'hourly',
      'update_frequency': '每天更新',
      'track_count': 100,
      'play_count': 12345,
      'link': 'https://music.163.com/#/discover/toplist?id=1',
      'extra': {'chart': 'soaring'},
    });
    expect(topList.id, 'rising');
    expect(topList.name, '飙升榜');
    expect(topList.source, 'netease');
    expect(topList.updateFrequency, '每天更新');
    expect(topList.updateTime, '每天更新');
    expect(topList.trackCount, 100);
    expect(topList.playCount, 12345);
    expect(topList.link, contains('toplist'));
    expect(topList.extra, {'chart': 'soaring'});

    final category = PlaylistCategory.fromJson({
      'id': 'c1',
      'name': '华语',
      'group': '语种',
      'source': 'qq',
      'count': 42,
      'hot': true,
      'extra': {'tag_id': '9'},
    });
    expect(category.count, 42);
    expect(category.hot, isTrue);
    expect(category.extra, {'tag_id': '9'});

    final parsed = ParsedSourceLink.fromJson(
      {
        'source': 'netease',
        'kind': 'playlist',
        'playlist': {
          'id': 'p9',
          'name': '海风把夜晚吹慢',
          'source': 'netease',
          'creator': '栖岸',
          'description': 'slow',
          'track_count': 2,
          'cover': 'https://cover.example/pl.jpg',
          'extra': {'specialid': '77'},
        },
      },
      tracks: const [
        RemoteTrack(
          id: 's1',
          name: '潮汐之间',
          artist: '林屿',
          album: '海岸线',
          source: 'netease',
          duration: 200,
        ),
      ],
    );
    expect(parsed.isCollection, isTrue);
    expect(parsed.playlist?.name, '海风把夜晚吹慢');
    expect(parsed.playlist?.creator, '栖岸');
    expect(parsed.playlist?.extra, {'specialid': '77'});
    expect(parsed.tracks, hasLength(1));
  });
}
