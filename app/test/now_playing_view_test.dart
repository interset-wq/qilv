import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shell/now_playing_sheet.dart';
import 'package:qilv/theme/app_theme.dart';

const _track = LocalTrack(
  path: '/music/test.flac',
  title: '测试歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  format: 'flac',
  size: 1024,
  duration: 215,
  favorite: false,
);

class _EmptyLyricsApi extends ApiClient {
  _EmptyLyricsApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<String> trackLyrics(String path) async => '';
}

class _FakePlayerController extends ChangeNotifier implements PlayerController {
  @override
  LocalTrack? get current => _track;

  @override
  List<LocalTrack> get queue => const [_track];

  @override
  bool get playing => false;

  @override
  Duration get position => const Duration(seconds: 12);

  @override
  Duration get duration => const Duration(seconds: 215);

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('full-screen player renders without a surrounding Scaffold', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _EmptyLyricsApi();
    final online = OnlineController(api);
    final library = LibraryController(api);
    final player = _FakePlayerController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(value: player),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: NowPlayingView(onClose: () {}, onOpenQueue: () {}),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('测试歌曲'), findsOneWidget);
    expect(find.byTooltip('收起播放器'), findsOneWidget);
    expect(find.byTooltip('定时关闭'), findsNothing);
    expect(find.text('定时'), findsOneWidget);
    expect(find.text('队列'), findsOneWidget);
    expect(find.text('喜欢'), findsOneWidget);

    final sliderBefore = tester.getRect(find.byType(Slider));
    final previousBefore = tester.getRect(find.byTooltip('上一首'));
    final timerBefore = tester.getRect(find.text('定时'));

    await tester.tap(find.text('歌词'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('测试歌曲'), findsNothing);
    expect(find.text('测试歌手'), findsNothing);
    expect(find.text('专辑 · 测试专辑'), findsNothing);
    expect(find.text('测试专辑'), findsNothing);
    expect(find.text('封面'), findsOneWidget);
    expect(find.text('定时'), findsOneWidget);
    expect(tester.getRect(find.byType(Slider)), sliderBefore);
    expect(tester.getRect(find.byTooltip('上一首')), previousBefore);
    expect(tester.getRect(find.text('定时')), timerBefore);
  });
}
