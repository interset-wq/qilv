import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/lyrics_preferences.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shell/now_playing_lyrics.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _LyricsApi extends ApiClient {
  _LyricsApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<String> trackLyrics(String path) async => '''
[ti:测试歌曲]
[00:01.00]First [00:01.50]line[00:02.50]
[00:01.00]第一行
[00:05.00]Second line
[00:05.00]第二行
[00:09.00]Third line
[00:12.00]Fourth line
[00:15.00]Fifth line
[00:18.00]Sixth line
[00:21.00]Seventh line
[00:24.00]Eighth line
''';
}

class _SeekPlayer extends ChangeNotifier implements PlayerController {
  final seeks = <Duration>[];

  @override
  LocalTrack? get current => _track;

  @override
  List<LocalTrack> get queue => const [_track];

  @override
  bool get playing => true;

  @override
  Duration get position => const Duration(seconds: 1);

  @override
  Duration get duration => const Duration(seconds: 215);

  @override
  bool get shuffle => false;

  @override
  PlaybackRepeat get repeat => PlaybackRepeat.all;

  @override
  bool get sleepActive => false;

  @override
  String get resolvedFormat => '';

  @override
  String get resolvedQuality => '';

  @override
  Object? get error => null;

  @override
  Future<void> seek(Duration value) async {
    seeks.add(value);
  }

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

class _LongLyricsApi extends ApiClient {
  _LongLyricsApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<String> trackLyrics(String path) async {
    final buffer = StringBuffer('[ti:测试歌曲]\n');
    for (var i = 1; i <= 80; i++) {
      final seconds = i * 3;
      final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
      final rest = (seconds % 60).toString().padLeft(2, '0');
      buffer.writeln('[$minutes:$rest.00]Line $i');
    }
    return buffer.toString();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LyricsPreferences.instance.resetForTest();
  });

  tearDown(() {
    LyricsPreferences.instance.resetForTest();
  });

  testWidgets(
    'playback lyrics render karaoke, toggle extras, and seek on line tap',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _LyricsApi();
      final online = OnlineController(api);
      final player = _SeekPlayer();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<OnlineController>.value(value: online),
            ChangeNotifierProvider<PlayerController>.value(value: player),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(body: NowPlayingLyrics(track: _track)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('First line'), findsOneWidget);
      expect(find.text('第一行'), findsOneWidget);
      expect(find.byType(ShaderMask), findsWidgets);

      await tester.tap(find.byTooltip('歌词设置'));
      await tester.pumpAndSettle();
      expect(find.text('显示翻译'), findsOneWidget);

      await tester.tap(find.text('显示翻译'));
      await tester.pumpAndSettle();
      expect(find.text('第一行'), findsNothing);
      expect(LyricsPreferences.instance.showTranslation, isFalse);

      await tester.tap(find.byTooltip('歌词提前 0.5 秒'));
      await tester.pump();
      expect(LyricsPreferences.instance.offsetMs, 500);

      await tester.tap(find.byTooltip('增大歌词字号'));
      await tester.pump();
      expect(LyricsPreferences.instance.fontScale, closeTo(1.1, 0.001));

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('显示翻译'), findsNothing);

      await tester.tap(find.text('Second line'));
      await tester.pumpAndSettle();
      expect(player.seeks, [const Duration(milliseconds: 4500)]);
    },
  );

  testWidgets('manual lyric scrolling pauses follow and offers return button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _LyricsApi();
    final online = OnlineController(api);
    final player = _SeekPlayer();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<PlayerController>.value(value: player),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(body: NowPlayingLyrics(track: _track)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('Second line'), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.text('回到当前'), findsOneWidget);

    await tester.tap(find.text('回到当前'));
    await tester.pumpAndSettle();
    expect(find.text('回到当前'), findsNothing);
  });

  testWidgets('return to current line works after scrolling lyrics to bottom', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _LongLyricsApi();
    final online = OnlineController(api);
    final player = _SeekPlayer();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<PlayerController>.value(value: player),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(body: NowPlayingLyrics(track: _track)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Line 1'), findsOneWidget);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -8000),
    );
    await tester.pumpAndSettle();
    expect(find.text('Line 80'), findsOneWidget);
    expect(find.text('Line 1').hitTestable(), findsNothing);
    expect(find.text('回到当前'), findsOneWidget);

    await tester.tap(find.text('回到当前'));
    await tester.pumpAndSettle();
    expect(find.text('回到当前'), findsNothing);
    expect(find.text('Line 1').hitTestable(), findsOneWidget);
  });
}
