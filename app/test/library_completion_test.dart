import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_completion.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/lyrics_source.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/toolbox/library_gaps_page.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

SourceCapability _capability({
  bool metadata = true,
  bool lyrics = true,
  bool previewOnly = false,
}) => SourceCapability(
  id: 'mock',
  name: 'Mock',
  search: true,
  metadata: metadata,
  stream: true,
  download: true,
  lyrics: lyrics,
  login: 'none',
  region: '',
  rateLimit: '',
  authorization: '',
  notes: const [],
  previewOnly: previewOnly,
);

MusicSource _source(String id, {bool metadata = true, bool lyrics = true}) =>
    MusicSource(
      id: id,
      name: id,
      search: true,
      capabilities: _capability(metadata: metadata, lyrics: lyrics),
    );

class _SearchApi extends ApiClient {
  _SearchApi(this.groups) : super(baseUrl: 'http://test.local', token: 't');

  final Map<String, List<Map<String, dynamic>>> groups;
  final searchedSources = <List<String>>[];

  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async {
    searchedSources.add(List.of(sourceIds));
    return {
      'query': query,
      'groups': [
        for (final source in sourceIds)
          {
            'source': source,
            'name': source,
            'songs': groups[source] ?? const [],
          },
      ],
    };
  }
}

Map<String, dynamic> _remoteSong(
  String source, {
  String title = '夜曲',
  String artist = '歌手',
  int duration = 200,
  String cover = '',
}) => {
  'id': '$source-1',
  'name': title,
  'artist': artist,
  'album': '专辑',
  'source': source,
  'duration': duration,
  'cover': cover,
};

const _localTrack = LocalTrack(
  path: '/music/night.mp3',
  title: '夜曲',
  artist: '歌手',
  album: '专辑',
  format: 'mp3',
  size: 1024,
  duration: 200,
  favorite: false,
);

Map<String, dynamic> _trackJson(LocalTrack track) => {
  'path': track.path,
  'title': track.title,
  'artist': track.artist,
  'album': track.album,
  'format': track.format,
  'size': track.size,
  'duration': track.duration,
  'favorite': track.favorite,
};

http.Response _json(Map<String, dynamic> body, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

class _CompletionBackend {
  _CompletionBackend(this.tracks);

  final List<Map<String, dynamic>> tracks;
  final coverBodies = <Map<String, dynamic>>[];
  final lyricsBodies = <Map<String, dynamic>>[];
  final searchBodies = <List<String>>[];

  late final MockClient client = MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'GET' && path == '/api/v1/toolbox/library-gaps') {
      return _json({
        'tracks': tracks,
        'missingCover': tracks.where((t) => t['missingCover'] == true).length,
        'missingLyrics': tracks.where((t) => t['missingLyrics'] == true).length,
        'total': tracks.length,
        'truncated': false,
      });
    }
    if (request.method == 'POST' && path == '/api/v1/tracks/cover') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      coverBodies.add(body);
      return _json({
        'track': {
          ..._trackJson(_localTrack),
          'path': body['path'],
          'cover': '/api/v1/tracks/cover?path=encoded',
        },
      });
    }
    if (request.method == 'POST' && path == '/api/v1/tracks/lyrics') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      lyricsBodies.add(body);
      return _json({'saved': true, 'path': body['path']});
    }
    if (request.method == 'POST' && path == '/api/v1/search') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final sources = (body['sources'] as List).cast<String>();
      searchBodies.add(sources);
      return _json({
        'groups': [
          for (final source in sources)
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
                  'cover': 'https://cover.example/night.jpg',
                },
              ],
            },
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/v1/sources/lyrics') {
      return _json({'lyrics': '[00:00]夜曲歌词'});
    }
    if (request.method == 'GET') {
      return _json({});
    }
    return _json({});
  });
}

Widget _pageApp(ApiClient api, OnlineController online) {
  final library = LibraryController(api);
  return MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<LibraryController>.value(value: library),
      ChangeNotifierProvider<OnlineController>.value(value: online),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: const LibraryGapsPage()),
  );
}

OnlineController _online(ApiClient api) => OnlineController(api)
  ..sources = [_source('mock')]
  ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');

void main() {
  test(
    'completion matcher respects source priority, lyrics, and cover filters',
    () async {
      final api = _SearchApi({
        'alpha': [_remoteSong('alpha')],
        'beta': [_remoteSong('beta', cover: 'https://cover.example/b.jpg')],
      });
      final online = OnlineController(api)
        ..sources = [_source('alpha'), _source('beta')]
        ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');

      final cover = await findCompletionMatch(
        online,
        _localTrack,
        requireCover: true,
      );
      expect(cover?.source, 'beta');
      expect(api.searchedSources.last, ['alpha', 'beta']);

      final lyrics = await findCompletionMatch(
        online,
        _localTrack,
        requireLyrics: true,
      );
      expect(lyrics?.source, 'alpha');

      final meta = await findCompletionMatch(online, _localTrack);
      expect(meta?.source, 'alpha');

      final mismatchApi = _SearchApi({
        'alpha': [_remoteSong('alpha', artist: '其他歌手', duration: 50)],
      });
      final mismatch = OnlineController(mismatchApi)
        ..sources = [_source('alpha')]
        ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
      expect(await findCompletionMatch(mismatch, _localTrack), isNull);

      final offline = OnlineController(api)
        ..sources = [_source('alpha')]
        ..online = const OnlineState.disabled();
      final before = api.searchedSources.length;
      expect(await findCompletionMatch(offline, _localTrack), isNull);
      expect(api.searchedSources.length, before);
    },
  );

  testWidgets(
    'missing media page completes covers and lyrics after confirmation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({});
      final backend = _CompletionBackend([
        {
          'track': _trackJson(_localTrack),
          'missingCover': true,
          'missingLyrics': true,
        },
      ]);
      final api = ApiClient(
        baseUrl: 'http://test.local',
        token: 't',
        client: backend.client,
      );
      await tester.pumpWidget(_pageApp(api, _online(api)));
      await tester.pumpAndSettle();

      expect(find.textContaining('发现 1 首缺少封面、1 首缺少歌词'), findsOneWidget);
      expect(find.text('缺封面'), findsOneWidget);
      expect(find.text('缺歌词'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('全选（已选 1 / 共 1 首）'), findsOneWidget);
      expect(find.text('补全封面（1）'), findsOneWidget);
      expect(find.text('补全歌词（1）'), findsOneWidget);

      await tester.tap(find.text('补全封面（1）'));
      await tester.pumpAndSettle();
      expect(find.text('补全缺失封面？'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(backend.coverBodies, isEmpty);

      await tester.tap(find.text('补全封面（1）'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '开始补全'));
      await tester.pumpAndSettle();
      expect(backend.searchBodies, [
        ['mock'],
      ]);
      expect(backend.coverBodies, [
        {
          'path': _localTrack.path,
          'url': 'https://cover.example/night.jpg',
          'source': 'mock',
        },
      ]);
      expect(find.text('封面补全：成功 1 首'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));

      await tester.tap(find.text('补全歌词（1）'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已存在的歌词文件不会被覆盖'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '开始补全'));
      await tester.pumpAndSettle();
      expect(backend.lyricsBodies, [
        {'path': _localTrack.path, 'lyrics': '[00:00]夜曲歌词'},
      ]);
      expect(find.text('歌词补全：成功 1 首'), findsOneWidget);
    },
  );

  testWidgets('missing media actions require online mode', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _CompletionBackend([
      {
        'track': _trackJson(_localTrack),
        'missingCover': true,
        'missingLyrics': false,
      },
    ]);
    final api = ApiClient(
      baseUrl: 'http://test.local',
      token: 't',
      client: backend.client,
    );
    final online = OnlineController(api)
      ..sources = [_source('mock')]
      ..online = const OnlineState.disabled();
    await tester.pumpWidget(_pageApp(api, online));
    await tester.pumpAndSettle();
    expect(find.textContaining('在线功能未开启'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('补全封面（1）'));
    await tester.pumpAndSettle();
    expect(find.textContaining('请先在「设置 → 音源与账号」中开启在线功能'), findsOneWidget);
    expect(backend.coverBodies, isEmpty);
  });

  test('loadLocalTrackLyrics reads SAF sidecar through platform bridge', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('qilv/android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'readTrackLyrics') return '[00:00]saf lyric';
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final api = ApiClient(
      baseUrl: 'http://test.local',
      token: 't',
      client: _CompletionBackend(const []).client,
    );
    const path =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsong.mp3';
    expect(await loadLocalTrackLyrics(api, path), '[00:00]saf lyric');
  });

  testWidgets('missing media page checks and writes SAF content lyrics', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    const firstPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsong1.mp3';
    const secondPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsong2.mp3';
    final writes = <Map<dynamic, dynamic>>[];
    const channel = MethodChannel('qilv/android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'readTrackLyrics') {
            final args = call.arguments as Map;
            return '${args['uri']}'.contains('song2') ? '[00:00]已有歌词' : '';
          }
          if (call.method == 'writeTrackLyrics') {
            writes.add(Map<dynamic, dynamic>.from(call.arguments as Map));
            return {'uri': '$firstPath.lrc', 'name': 'song1.lrc'};
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final firstTrack = LocalTrack(
      path: firstPath,
      title: '夜曲',
      artist: '歌手',
      album: '专辑',
      format: 'mp3',
      size: 1024,
      duration: 200,
      favorite: false,
    );
    final secondTrack = LocalTrack(
      path: secondPath,
      title: '晴天',
      artist: '歌手',
      album: '专辑',
      format: 'mp3',
      size: 1024,
      duration: 200,
      favorite: false,
    );
    final backend = _CompletionBackend([
      {
        'track': _trackJson(firstTrack),
        'missingCover': false,
        'missingLyrics': false,
        'contentLyricsCheck': true,
      },
      {
        'track': _trackJson(secondTrack),
        'missingCover': false,
        'missingLyrics': false,
        'contentLyricsCheck': true,
      },
    ]);
    final api = ApiClient(
      baseUrl: 'http://test.local',
      token: 't',
      client: backend.client,
    );
    await tester.pumpWidget(_pageApp(api, _online(api)));
    await tester.pumpAndSettle();

    expect(find.textContaining('发现 0 首缺少封面、1 首缺少歌词'), findsOneWidget);
    expect(find.text('缺封面'), findsNothing);
    expect(find.text('缺歌词'), findsOneWidget);
    expect(find.text('夜曲'), findsOneWidget);
    expect(find.text('晴天'), findsNothing);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('补全歌词（1）'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始补全'));
    await tester.pumpAndSettle();

    expect(writes, [
      {'uri': firstPath, 'lyrics': '[00:00]夜曲歌词'},
    ]);
    expect(backend.lyricsBodies, isEmpty);
    expect(find.text('歌词补全：成功 1 首'), findsOneWidget);
  });
}
