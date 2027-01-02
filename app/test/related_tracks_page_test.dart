import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shared/qilv_layout.dart';
import 'package:qilv/features/shell/now_playing_metadata.dart';
import 'package:qilv/theme/qilv_art.dart';

class _RelatedApi extends ApiClient {
  _RelatedApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => const [];

  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async => {
    'query': query,
    'groups': [
      {
        'source': 'netease',
        'name': '网易云音乐',
        'songs': [
          {
            'id': 'n1',
            'name': '云村歌曲',
            'artist': '测试歌手',
            'album': '测试专辑',
            'source': 'netease',
            'duration': 210,
          },
        ],
      },
      {
        'source': 'qq',
        'name': 'QQ 音乐',
        'songs': [
          {
            'id': 'q1',
            'name': 'QQ歌曲',
            'artist': '测试歌手',
            'album': '测试专辑',
            'source': 'qq',
            'duration': 220,
          },
        ],
      },
      {'source': 'kugou', 'name': '酷狗音乐', 'songs': [], 'error': '暂时不可用'},
    ],
  };
}

class _NullPlayer extends ChangeNotifier implements PlayerController {
  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LocalRelatedApi extends _RelatedApi {
  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => const [
    LocalTrack(
      path: '/music/local.flac',
      title: '本地歌曲',
      artist: '测试歌手',
      album: '测试专辑',
      format: 'flac',
      size: 1024,
      duration: 190,
      favorite: false,
    ),
  ];
}

SourceCapability _capability(String id, String name) => SourceCapability(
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

const _track = LocalTrack(
  path: '/music/seed.flac',
  title: '种子歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  format: 'flac',
  size: 1024,
  duration: 180,
  favorite: false,
);

void main() {
  testWidgets(
    'related artist page searches multiple online sources and filters',
    (tester) async {
      final api = _RelatedApi();
      final online = OnlineController(api)
        ..sources = [
          MusicSource(
            id: 'netease',
            name: '网易云音乐',
            search: true,
            capabilities: _capability('netease', '网易云音乐'),
          ),
          MusicSource(
            id: 'qq',
            name: 'QQ 音乐',
            search: true,
            capabilities: _capability('qq', 'QQ 音乐'),
          ),
          MusicSource(
            id: 'kugou',
            name: '酷狗音乐',
            search: true,
            capabilities: _capability('kugou', '酷狗音乐'),
          ),
        ]
        ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<OnlineController>.value(value: online),
          ],
          child: MaterialApp(
            home: Scaffold(
              backgroundColor: const Color(0xFF152530),
              body: Center(child: NowPlayingMetadata(track: _track)),
            ),
          ),
        ),
      );
      await tester.tap(find.text('测试歌手'));
      await tester.pumpAndSettle();

      expect(find.text('云村歌曲'), findsOneWidget);
      expect(find.text('QQ歌曲'), findsOneWidget);
      expect(find.text('部分在线音源暂时无法搜索，请稍后再试。'), findsOneWidget);
      expect(find.textContaining('酷狗音乐：暂时不可用'), findsNothing);
      expect(find.textContaining('暂时不可用'), findsNothing);
      expect(find.text('全部'), findsOneWidget);
      final avatar = find.byType(QilvArtistAvatar);
      expect(avatar, findsOneWidget);
      expect(tester.getSize(avatar), const Size(78, 78));
      expect(find.text('歌曲'), findsOneWidget);
      expect(find.text('歌手'), findsOneWidget);
      expect(
        find.descendant(of: avatar, matching: find.text('测')),
        findsOneWidget,
      );
      expect(find.textContaining('通过搜索 API'), findsNothing);

      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is QilvSourcePill && widget.label == 'QQ 音乐',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('QQ歌曲'), findsOneWidget);
      expect(find.text('云村歌曲'), findsNothing);
    },
  );

  testWidgets('related artist page has a local source filter', (tester) async {
    final api = _LocalRelatedApi();
    final online = OnlineController(api)
      ..sources = [
        MusicSource(
          id: 'netease',
          name: '网易云音乐',
          search: true,
          capabilities: _capability('netease', '网易云音乐'),
        ),
        MusicSource(
          id: 'qq',
          name: 'QQ 音乐',
          search: true,
          capabilities: _capability('qq', 'QQ 音乐'),
        ),
      ]
      ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<LibraryController>.value(
            value: LibraryController(api),
          ),
          ChangeNotifierProvider<PlayerController>.value(value: _NullPlayer()),
        ],
        child: MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF152530),
            body: Center(child: NowPlayingMetadata(track: _track)),
          ),
        ),
      ),
    );
    await tester.tap(find.text('测试歌手'));
    await tester.pumpAndSettle();

    expect(find.text('本地'), findsOneWidget);
    expect(find.text('本地歌曲'), findsOneWidget);
    expect(find.text('云村歌曲'), findsOneWidget);
    expect(find.text('QQ歌曲'), findsOneWidget);

    await tester.tap(find.text('QQ 音乐').first);
    await tester.pumpAndSettle();
    expect(find.text('本地歌曲'), findsNothing);
    expect(find.text('云村歌曲'), findsNothing);
    expect(find.text('QQ歌曲'), findsOneWidget);

    await tester.tap(find.text('本地'));
    await tester.pumpAndSettle();
    expect(find.text('本地歌曲'), findsOneWidget);
    expect(find.text('QQ歌曲'), findsNothing);
  });

  testWidgets('album page fades header into content surface without a seam', (
    tester,
  ) async {
    final api = _LocalRelatedApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(
            value: LibraryController(api),
          ),
          ChangeNotifierProvider<PlayerController>.value(value: _NullPlayer()),
        ],
        child: MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF152530),
            body: Center(child: NowPlayingMetadata(track: _track)),
          ),
        ),
      ),
    );
    await tester.tap(find.text('测试专辑'));
    await tester.pumpAndSettle();

    expect(find.text('本地曲库 · 1 首'), findsOneWidget);
    final fadeStrips = tester
        .widgetList<Container>(find.byType(Container))
        .where((container) {
          final decoration = container.decoration;
          return decoration is BoxDecoration &&
              decoration.gradient is LinearGradient &&
              container.constraints?.maxHeight == 32;
        });
    expect(fadeStrips, isNotEmpty);
  });
}
