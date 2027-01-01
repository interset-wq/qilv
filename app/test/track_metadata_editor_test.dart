import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/library/track_metadata_actions.dart';

class _MetadataApi extends ApiClient {
  _MetadataApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  LocalTrack track = const LocalTrack(
    path: '/music/晴天 - 周杰伦.mp3',
    title: '周杰伦',
    artist: '晴天',
    album: '',
    format: 'mp3',
    size: 1024,
    duration: 200,
    favorite: false,
  );
  String? savedTitle;
  String? savedArtist;
  String? savedAlbum;
  String? savedCoverUrl;
  String? savedCoverSource;

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => [track];

  @override
  Future<List<LocalTrack>> favorites() async => const [];

  @override
  Future<List<LibraryRoot>> roots() async => const [];

  @override
  Future<List<PlaylistInfo>> playlists() async => const [];

  @override
  Future<List<PlayHistoryEntry>> playHistory({int limit = 50}) async =>
      const [];

  @override
  Future<LocalTrack> updateTrackMetadata({
    required String path,
    required String title,
    required String artist,
    required String album,
    String coverUrl = '',
    String coverSource = '',
  }) async {
    savedTitle = title;
    savedArtist = artist;
    savedAlbum = album;
    savedCoverUrl = coverUrl;
    savedCoverSource = coverSource;
    track = LocalTrack(
      path: path,
      title: title,
      artist: artist,
      album: album,
      format: track.format,
      size: track.size,
      duration: track.duration,
      favorite: track.favorite,
      cover: coverUrl.trim().isEmpty ? '' : '/api/v1/tracks/cover?path=$path',
    );
    return track;
  }
}

class _SearchApi extends _MetadataApi {
  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async => {
    'query': query,
    'groups': [
      {
        'source': 'mock',
        'name': 'Mock',
        'songs': [
          {
            'id': 'song-1',
            'name': '夜曲',
            'artist': '周杰伦',
            'album': '十一月的萧邦',
            'source': 'mock',
            'duration': 225,
            'cover': 'https://cover.example/night.jpg',
          },
        ],
      },
    ],
  };
}

class _MixedSearchApi extends _SearchApi {
  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async {
    if (sourceIds.contains('broken')) {
      return {
        'query': query,
        'groups': [
          {
            'source': 'broken',
            'error': 'provider upstream 502 bad gateway',
            'songs': <Object>[],
          },
        ],
      };
    }
    return super.searchOnline(query, sourceIds, credentials: credentials);
  }
}

class _FailingSearchApi extends _MetadataApi {
  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async => {
    'query': query,
    'groups': [
      {
        'source': sourceIds.first,
        'error': 'provider timeout detail',
        'songs': <Object>[],
      },
    ],
  };
}

class _FakePlayer extends ChangeNotifier implements PlayerController {
  LocalTrack? updated;

  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  Future<void> updateTrackMetadata(LocalTrack track) async {
    updated = track;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SourceCapability _capability({String id = 'mock', String name = 'Mock'}) =>
    SourceCapability(
      id: id,
      name: name,
      search: true,
      metadata: true,
      stream: true,
      download: true,
      lyrics: true,
      login: 'none',
      region: '',
      rateLimit: '',
      authorization: '',
      notes: const [],
    );

MusicSource _source({String id = 'mock', String name = 'Mock'}) => MusicSource(
  id: id,
  name: name,
  search: true,
  capabilities: _capability(id: id, name: name),
);

Future<({_MetadataApi api, _FakePlayer player})> _openEditor(
  WidgetTester tester, {
  required _MetadataApi api,
  required LocalTrack track,
  bool onlineEnabled = false,
  List<MusicSource>? sources,
  bool startOnlineMatch = false,
}) async {
  final library = LibraryController(api)..tracks = [track];
  final online = OnlineController(api);
  if (onlineEnabled) {
    online
      ..sources = sources ?? [_source()]
      ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
  }
  final player = _FakePlayer();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider<LibraryController>.value(value: library),
        ChangeNotifierProvider<OnlineController>.value(value: online),
        ChangeNotifierProvider<PlayerController>.value(value: player),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => editLocalTrackMetadata(
                  context,
                  track,
                  startOnlineMatch: startOnlineMatch,
                ),
                child: const Text('校准'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('校准'));
  await tester.pumpAndSettle();
  return (api: api, player: player);
}

void main() {
  testWidgets('filename order calibration updates metadata and live track', (
    tester,
  ) async {
    final api = _MetadataApi();
    const track = LocalTrack(
      path: '/music/晴天 - 周杰伦.mp3',
      title: '周杰伦',
      artist: '晴天',
      album: '',
      format: 'mp3',
      size: 1024,
      duration: 200,
      favorite: false,
    );
    final env = await _openEditor(tester, api: api, track: track);
    expect(find.text('校准歌曲信息'), findsOneWidget);
    expect(find.text('歌手 - 歌曲'), findsOneWidget);
    expect(find.text('歌曲 - 歌手'), findsOneWidget);

    await tester.tap(find.text('歌曲 - 歌手'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller?.text,
      '晴天',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller?.text,
      '周杰伦',
    );

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(api.savedTitle, '晴天');
    expect(api.savedArtist, '周杰伦');
    expect(env.player.updated?.title, '晴天');
    expect(env.player.updated?.artist, '周杰伦');
    expect(find.text('歌曲信息已更新'), findsOneWidget);
  });

  testWidgets('online match fills metadata and completes cover', (
    tester,
  ) async {
    final api = _SearchApi()
      ..track = const LocalTrack(
        path: '/music/night.mp3',
        title: '夜曲',
        artist: '周杰伦',
        album: '',
        format: 'mp3',
        size: 1024,
        duration: 225,
        favorite: false,
      );
    final env = await _openEditor(
      tester,
      api: api,
      track: api.track,
      onlineEnabled: true,
    );
    expect(find.text('封面预览'), findsOneWidget);

    await tester.ensureVisible(find.text('在线匹配'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('在线匹配'));
    await tester.pumpAndSettle();
    expect(find.text('周杰伦 · 十一月的萧邦 · Mock'), findsOneWidget);
    await tester.ensureVisible(find.text('周杰伦 · 十一月的萧邦 · Mock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周杰伦 · 十一月的萧邦 · Mock'));
    await tester.pump();
    await tester.ensureVisible(find.text('保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(api.savedCoverUrl, 'https://cover.example/night.jpg');
    expect(api.savedCoverSource, 'mock');
    expect(api.savedAlbum, '十一月的萧邦');
    expect(env.player.updated?.cover, isNotEmpty);
    expect(find.text('歌曲信息与封面已更新'), findsOneWidget);
  });

  testWidgets('quick cover action starts online match automatically', (
    tester,
  ) async {
    final api = _SearchApi()
      ..track = const LocalTrack(
        path: '/music/night.mp3',
        title: '夜曲',
        artist: '周杰伦',
        album: '',
        format: 'mp3',
        size: 1024,
        duration: 225,
        favorite: false,
      );
    await _openEditor(
      tester,
      api: api,
      track: api.track,
      onlineEnabled: true,
      startOnlineMatch: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('周杰伦 · 十一月的萧邦 · Mock'), findsOneWidget);
    await tester.ensureVisible(find.text('周杰伦 · 十一月的萧邦 · Mock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周杰伦 · 十一月的萧邦 · Mock'));
    await tester.pump();
    await tester.ensureVisible(find.text('保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(api.savedCoverUrl, 'https://cover.example/night.jpg');
  });

  testWidgets(
    'online match handles narrow phones and suppresses partial errors',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _MixedSearchApi()
        ..track = const LocalTrack(
          path: '/music/night.mp3',
          title: '夜曲',
          artist: '周杰伦',
          album: '',
          format: 'mp3',
          size: 1024,
          duration: 225,
          favorite: false,
        );
      await _openEditor(
        tester,
        api: api,
        track: api.track,
        onlineEnabled: true,
        sources: [
          _source(id: 'broken', name: 'Broken'),
          _source(),
        ],
      );
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('在线匹配'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('在线匹配'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('周杰伦 · 十一月的萧邦 · Mock'), findsOneWidget);
      expect(find.textContaining('部分来源'), findsNothing);
      expect(find.textContaining('502'), findsNothing);
      expect(find.textContaining('在线匹配失败'), findsNothing);
    },
  );

  testWidgets('failed online match shows a concise message', (tester) async {
    final api = _FailingSearchApi()
      ..track = const LocalTrack(
        path: '/music/night.mp3',
        title: '夜曲',
        artist: '周杰伦',
        album: '',
        format: 'mp3',
        size: 1024,
        duration: 225,
        favorite: false,
      );
    await _openEditor(tester, api: api, track: api.track, onlineEnabled: true);
    await tester.ensureVisible(find.text('在线匹配'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('在线匹配'));
    await tester.pumpAndSettle();
    expect(find.text('暂时无法匹配，请稍后重试'), findsOneWidget);
    expect(find.textContaining('provider timeout'), findsNothing);
  });

  testWidgets('swap button reverses title and artist fields', (tester) async {
    final api = _MetadataApi();
    const track = LocalTrack(
      path: '/music/track.mp3',
      title: '晴天',
      artist: '周杰伦',
      album: '',
      format: 'mp3',
      size: 1024,
      duration: 200,
      favorite: false,
    );
    await _openEditor(tester, api: api, track: track);
    await tester.tap(find.text('交换歌手与歌名'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller?.text,
      '周杰伦',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller?.text,
      '晴天',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(api.savedTitle, '周杰伦');
    expect(api.savedArtist, '晴天');
  });
}
