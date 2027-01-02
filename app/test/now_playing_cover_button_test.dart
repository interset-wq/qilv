import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shell/now_playing_sheet.dart';
import 'package:qilv/theme/app_theme.dart';

const _placeholderTrack = LocalTrack(
  path: '/music/night.mp3',
  title: '夜曲',
  artist: '周杰伦',
  album: '',
  format: 'mp3',
  size: 1024,
  duration: 225,
  favorite: false,
);

class _CoverApi extends ApiClient {
  _CoverApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  LocalTrack track = _placeholderTrack;
  String? savedCoverUrl;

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
  Future<String> trackLyrics(String path) async => '';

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

  @override
  Future<LocalTrack> updateTrackMetadata({
    required String path,
    required String title,
    required String artist,
    required String album,
    String coverUrl = '',
    String coverSource = '',
  }) async {
    savedCoverUrl = coverUrl;
    track = LocalTrack(
      path: path,
      title: title,
      artist: artist,
      album: album,
      format: track.format,
      size: track.size,
      duration: track.duration,
      favorite: track.favorite,
      cover: coverUrl.isEmpty
          ? ''
          : '/api/v1/tracks/cover?path=${Uri.encodeQueryComponent(path)}&v=1',
    );
    return track;
  }
}

class _CoverPlayer extends ChangeNotifier implements PlayerController {
  _CoverPlayer(this._current);

  LocalTrack? _current;

  @override
  LocalTrack? get current => _current;

  @override
  List<LocalTrack> get queue => [?_current];

  @override
  bool get playing => false;

  @override
  Duration get position => const Duration(seconds: 5);

  @override
  Duration get duration => const Duration(seconds: 225);

  @override
  bool get shuffle => false;

  @override
  PlaybackRepeat get repeat => PlaybackRepeat.all;

  @override
  bool get sleepActive => false;

  @override
  double get playbackRate => 1.0;

  @override
  Future<void> setPlaybackRate(double rate) async {}

  @override
  String get resolvedFormat => '';

  @override
  String get resolvedQuality => '';

  @override
  Object? get error => null;

  @override
  Future<void> seek(Duration value) async {}

  @override
  Future<void> toggle() async {}

  @override
  Future<void> previous() async {}

  @override
  Future<void> next() async {}

  @override
  void toggleShuffle() {}

  @override
  void cycleRepeat() {}

  @override
  Future<void> updateTrackMetadata(LocalTrack track) async {
    if (_current?.path == track.path) {
      _current = track;
      notifyListeners();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(_CoverApi api, OnlineController online, _CoverPlayer player) =>
    MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider<LibraryController>.value(
          value: LibraryController(api),
        ),
        ChangeNotifierProvider<OnlineController>.value(value: online),
        ChangeNotifierProvider<PlayerController>.value(value: player),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: NowPlayingView(onClose: () {}, onOpenQueue: () {}),
        ),
      ),
    );

OnlineController _online(_CoverApi api) {
  const capability = SourceCapability(
    id: 'mock',
    name: 'Mock',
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
  );
  return OnlineController(api)
    ..sources = [
      const MusicSource(
        id: 'mock',
        name: 'Mock',
        search: true,
        capabilities: capability,
      ),
    ]
    ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
}

void main() {
  testWidgets('placeholder cover offers quick cover completion on playback', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _CoverApi();
    final player = _CoverPlayer(_placeholderTrack);
    await tester.pumpWidget(_app(api, _online(api), player));
    await tester.pumpAndSettle();

    expect(find.text('补封面'), findsOneWidget);
    await tester.tap(find.text('补封面'));
    await tester.pumpAndSettle();

    expect(find.text('校准歌曲信息'), findsOneWidget);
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
    expect(player.current?.cover, isNotEmpty);
    expect(find.text('补封面'), findsNothing);
  });

  testWidgets('track with cover does not show quick cover button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _CoverApi()
      ..track = const LocalTrack(
        path: '/music/with-cover.mp3',
        title: '有封面',
        artist: '歌手',
        album: '专辑',
        format: 'mp3',
        size: 1024,
        duration: 180,
        favorite: false,
        cover: 'https://cover.example/has.jpg',
      );
    await tester.pumpWidget(_app(api, _online(api), _CoverPlayer(api.track)));
    await tester.pump();

    expect(find.text('补封面'), findsNothing);
    expect(find.text('有封面'), findsOneWidget);
  });
}
