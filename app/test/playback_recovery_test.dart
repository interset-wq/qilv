import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';

class _RecoveryApi extends ApiClient {
  _RecoveryApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final List<String> searchedSources = [];

  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async {
    searchedSources.addAll(sourceIds);
    final source = sourceIds.isEmpty ? '' : sourceIds.first;
    return {
      'query': query,
      'groups': [
        {
          'source': source,
          'name': source,
          'songs': [
            {
              'id': '$source-1',
              'name': '夜曲',
              'artist': '歌手',
              'album': '专辑',
              'source': source,
              'duration': 200,
              'ext': 'flac',
              'cover': 'https://cover.example/$source.jpg',
            },
          ],
        },
      ],
    };
  }
}

SourceCapability _capability({bool stream = true, bool previewOnly = false}) =>
    SourceCapability(
      id: 'id',
      name: 'name',
      search: true,
      metadata: true,
      stream: stream,
      download: true,
      lyrics: true,
      login: 'none',
      region: '',
      rateLimit: '',
      authorization: '',
      notes: const [],
      previewOnly: previewOnly,
    );

MusicSource _source(
  String id,
  String name, {
  bool stream = true,
  bool previewOnly = false,
}) => MusicSource(
  id: id,
  name: name,
  search: true,
  capabilities: _capability(stream: stream, previewOnly: previewOnly),
);

void main() {
  test(
    'alternate source skips current, preview-only, and non-stream sources',
    () async {
      final api = _RecoveryApi();
      final online = OnlineController(api)
        ..sources = [
          _source('netease', '网易云音乐'),
          _source('preview', '仅试听', previewOnly: true),
          _source('download_only', '仅下载', stream: false),
          _source('qq', 'QQ 音乐'),
        ]
        ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
      const track = LocalTrack(
        path: 'https://cdn.example/old',
        title: '夜曲',
        artist: '歌手',
        album: '专辑',
        format: 'mp3',
        size: 0,
        duration: 202,
        favorite: false,
        remoteSource: 'netease',
        remoteId: 'n1',
        remotePayload: {
          'id': 'n1',
          'name': '夜曲',
          'artist': '歌手',
          'source': 'netease',
        },
      );

      final replacement = await online.findAlternateSource(track);
      expect(replacement, isNotNull);
      expect(replacement!.remoteSource, 'qq');
      expect(replacement.remoteId, 'qq-1');
      expect(replacement.path, isEmpty);
      expect(replacement.remoteQuality, 'auto');
      expect(replacement.remotePayload?['id'], 'qq-1');
      expect(api.searchedSources, ['qq']);

      final excluded = await online.findAlternateSource(
        track,
        excludedSources: {'netease', 'qq'},
      );
      expect(excluded, isNull);
    },
  );

  test(
    'alternate source advances to the next provider as sources are excluded',
    () async {
      final api = _RecoveryApi();
      final online = OnlineController(api)
        ..sources = [
          _source('netease', '网易云音乐'),
          _source('qq', 'QQ 音乐'),
          _source('migu', '咪咕音乐'),
          _source('kugou', '酷狗音乐'),
        ]
        ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
      const track = LocalTrack(
        path: 'https://cdn.example/old',
        title: '夜曲',
        artist: '歌手',
        album: '专辑',
        format: 'mp3',
        size: 0,
        duration: 202,
        favorite: false,
        remoteSource: 'netease',
        remoteId: 'n1',
        remotePayload: {
          'id': 'n1',
          'name': '夜曲',
          'artist': '歌手',
          'source': 'netease',
        },
      );

      final first = await online.findAlternateSource(track);
      expect(first?.remoteSource, 'qq');
      final second = await online.findAlternateSource(
        track,
        excludedSources: {'netease', 'qq'},
      );
      expect(second?.remoteSource, 'migu');
      final third = await online.findAlternateSource(
        track,
        excludedSources: {'netease', 'qq', 'migu'},
      );
      expect(third?.remoteSource, 'kugou');
      final exhausted = await online.findAlternateSource(
        track,
        excludedSources: {'netease', 'qq', 'migu', 'kugou'},
      );
      expect(exhausted, isNull);
      expect(api.searchedSources, ['qq', 'migu', 'kugou']);
    },
  );

  test('preview-only track searches full sources for a replacement', () async {
    final api = _RecoveryApi();
    final online = OnlineController(api)
      ..sources = [
        _source('soda', '汽水音乐', previewOnly: true),
        _source('netease', '网易云音乐'),
        _source('qq', 'QQ 音乐'),
      ]
      ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
    const track = LocalTrack(
      path: 'https://cdn.example/preview',
      title: '夜曲',
      artist: '歌手',
      album: '专辑',
      format: 'm4a',
      size: 0,
      duration: 202,
      favorite: false,
      remoteSource: 'soda',
      remoteId: 's1',
      remotePayload: {
        'id': 's1',
        'name': '夜曲',
        'artist': '歌手',
        'source': 'soda',
      },
    );

    final replacement = await online.findAlternateSource(track);
    expect(replacement, isNotNull);
    expect(replacement!.remoteSource, 'netease');
    expect(api.searchedSources, ['netease']);
  });

  test('alternate source requires online mode and remote tracks', () async {
    final api = _RecoveryApi();
    final online = OnlineController(api)
      ..sources = [_source('qq', 'QQ 音乐')]
      ..online = const OnlineState.disabled();
    const remote = LocalTrack(
      path: '',
      title: '夜曲',
      artist: '歌手',
      album: '',
      format: '',
      size: 0,
      duration: 200,
      favorite: false,
      remoteSource: 'netease',
      remoteId: 'n1',
      remotePayload: {
        'id': 'n1',
        'name': '夜曲',
        'artist': '歌手',
        'source': 'netease',
      },
    );
    expect(await online.findAlternateSource(remote), isNull);

    online.online = const OnlineState(
      enabled: true,
      acceptedAt: '',
      notice: '',
    );
    const local = LocalTrack(
      path: '/music/a.flac',
      title: '夜曲',
      artist: '歌手',
      album: '',
      format: 'flac',
      size: 1,
      duration: 200,
      favorite: false,
    );
    expect(await online.findAlternateSource(local), isNull);
  });
}
