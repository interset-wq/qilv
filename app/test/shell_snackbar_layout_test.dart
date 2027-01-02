import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/assistant_controller.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/features/shell/app_shell.dart';
import 'package:qilv/features/shell/mini_player.dart';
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
  Object? get error => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpShell(WidgetTester tester, {PlayerController? player}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider<SettingsController>.value(
          value: SettingsController(),
        ),
        ChangeNotifierProvider<LibraryController>.value(
          value: LibraryController(api),
        ),
        ChangeNotifierProvider<OnlineController>.value(
          value: OnlineController(api),
        ),
        ChangeNotifierProvider<AssistantController>.value(
          value: AssistantController(api),
        ),
        if (player != null)
          ChangeNotifierProvider<PlayerController>.value(value: player),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('snackbars stay above the bottom navigation', (tester) async {
    await _pumpShell(tester);
    final context = tester.element(find.text('曲库'));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('测试消息')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final snackBar = tester.getRect(find.text('测试消息'));
    final nav = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '主导航',
      ),
    );
    expect(snackBar.bottom, lessThanOrEqualTo(nav.top));
  });

  testWidgets('snackbars stay above the mini player and bottom navigation', (
    tester,
  ) async {
    await _pumpShell(tester, player: _FakePlayerController());
    expect(find.byType(MiniPlayer), findsOneWidget);
    final context = tester.element(find.text('曲库'));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('测试消息')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final snackBar = tester.getRect(find.text('测试消息'));
    final miniPlayer = tester.getRect(find.byType(MiniPlayer));
    expect(snackBar.bottom, lessThanOrEqualTo(miniPlayer.top));
  });
}
