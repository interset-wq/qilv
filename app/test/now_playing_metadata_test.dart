import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/shell/now_playing_metadata.dart';

class _EmptyTracksApi extends ApiClient {
  _EmptyTracksApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  bool songSearchCalled = false;
  bool albumSearchCalled = false;
  SearchKind? lastCollectionKind;

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => const [];

  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async {
    songSearchCalled = true;
    return {'query': query, 'groups': const []};
  }

  @override
  Future<Map<String, dynamic>> searchOnlineCollections(
    SearchKind kind,
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async {
    albumSearchCalled = true;
    lastCollectionKind = kind;
    return {
      'query': query,
      'type': kind.name,
      'groups': [
        {
          'source': 'netease',
          'name': '网易云音乐',
          'playlists': [
            {
              'id': 'album-1',
              'name': '测试专辑',
              'source': 'netease',
              'track_count': 12,
              'creator': '测试歌手',
            },
          ],
        },
      ],
    };
  }
}

const _track = LocalTrack(
  path: '/music/test.flac',
  title: '测试歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  format: 'flac',
  size: 1024 * 1024 * 12,
  duration: 215,
  favorite: false,
);

const _multiArtistTrack = LocalTrack(
  path: '/music/duet.flac',
  title: '合唱歌曲',
  artist: '周杰伦 / 费玉清、林俊杰 feat. 张惠妹',
  album: '测试专辑',
  format: 'flac',
  size: 1024 * 1024 * 12,
  duration: 215,
  favorite: false,
);

Widget _app([LocalTrack track = _track]) => Provider<ApiClient>.value(
  value: _EmptyTracksApi(),
  child: MaterialApp(
    home: Scaffold(
      backgroundColor: const Color(0xFF152530),
      body: Center(child: NowPlayingMetadata(track: track)),
    ),
  ),
);

void main() {
  testWidgets('now playing metadata shows separate artist and album', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    expect(find.text('测试歌曲'), findsOneWidget);
    expect(find.text('测试歌手'), findsOneWidget);
    expect(find.text('测试专辑'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
  });

  testWidgets('title tap searches songs with the same name', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('测试歌曲'));
    await tester.pumpAndSettle();
    expect(find.text('同名歌曲'), findsOneWidget);
    expect(find.text('测试歌曲'), findsWidgets);
    expect(find.text('歌曲信息'), findsNothing);
    expect(find.textContaining('个在线音源'), findsNothing);
    expect(find.textContaining('个音源'), findsNothing);
    expect(find.textContaining('首在线'), findsNothing);
    expect(find.textContaining('首本地'), findsNothing);
    expect(find.text('曲目'), findsNothing);
  });

  testWidgets('artist and album open related collection pages', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('测试歌手'));
    await tester.pumpAndSettle();
    expect(find.text('歌手'), findsOneWidget);
    expect(find.text('没有找到相关曲目'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试专辑'));
    await tester.pumpAndSettle();
    expect(find.text('专辑'), findsOneWidget);
    expect(find.text('没有找到相关专辑'), findsOneWidget);
  });

  testWidgets('album tap runs album collection search instead of song search', (
    tester,
  ) async {
    final api = _EmptyTracksApi();
    final online = OnlineController(api)
      ..sources = [
        MusicSource(
          id: 'netease',
          name: '网易云音乐',
          search: true,
          capabilities: const SourceCapability(
            id: 'netease',
            name: '网易云音乐',
            search: true,
            metadata: true,
            stream: true,
            download: true,
            lyrics: true,
            login: 'none',
            region: '',
            rateLimit: '',
            authorization: '',
            notes: [],
            searchAlbum: true,
          ),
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
    await tester.tap(find.text('测试专辑'));
    await tester.pumpAndSettle();

    expect(api.songSearchCalled, isFalse);
    expect(api.albumSearchCalled, isTrue);
    expect(api.lastCollectionKind, SearchKind.album);
    expect(find.text('在线专辑 · 1 个'), findsOneWidget);
    expect(find.text('测试歌手 · 网易云音乐'), findsOneWidget);
  });

  testWidgets('multi-artist names are separately clickable', (tester) async {
    await tester.pumpWidget(_app(_multiArtistTrack));
    expect(find.text('周杰伦'), findsOneWidget);
    expect(find.text('费玉清'), findsOneWidget);
    expect(find.text('林俊杰'), findsOneWidget);
    expect(find.text('张惠妹'), findsOneWidget);
    expect(find.textContaining('/'), findsNWidgets(3));

    await tester.tap(find.text('费玉清'));
    await tester.pumpAndSettle();
    expect(find.text('歌手'), findsOneWidget);
    expect(find.text('费玉清'), findsOneWidget);
    expect(find.text('没有找到相关曲目'), findsOneWidget);
  });
}
