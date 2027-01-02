import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/shell/shell_navigation.dart';
import 'package:qilv/features/shell/topbar.dart';
import 'package:qilv/theme/app_theme.dart';

class _TestOnlineController extends OnlineController {
  _TestOnlineController(super.api);

  void setOnlineForTest(OnlineState value) {
    online = value;
    notifyListeners();
  }
}

Widget _topBar({
  required ShellScreen screen,
  required VoidCallback onBack,
  bool canGoBack = false,
  OnlineController? online,
}) {
  void navigate(ShellScreen target, {bool root = false}) {}
  final app = MaterialApp(
    theme: AppTheme.light(),
    home: ShellScope(
      current: screen,
      navigate: navigate,
      back: onBack,
      canGoBack: canGoBack,
      librarySection: LibrarySection.songs,
      selectLibrarySection: (_) {},
      child: const Scaffold(body: QilvTopBar()),
    ),
  );
  if (online == null) return app;
  return ChangeNotifierProvider<OnlineController>.value(
    value: online,
    child: app,
  );
}

void main() {
  test('sources are managed as a secondary settings page', () {
    expect(ShellScreen.sources.isSecondary, isTrue);
    expect(ShellScreen.sources.isOnlineContext, isFalse);
    expect(ShellScreen.collections.isOnlineContext, isTrue);
  });

  testWidgets('compact online tabs omit the source management tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _topBar(screen: ShellScreen.discover, onBack: () {}),
    );
    await tester.pump();
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('榜单'), findsOneWidget);
    expect(find.text('歌单'), findsOneWidget);
    expect(find.text('音源'), findsNothing);
  });

  testWidgets('compact discover header tabs hide before online is enabled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    final online = _TestOnlineController(api);
    await tester.pumpWidget(
      _topBar(screen: ShellScreen.discover, onBack: () {}, online: online),
    );
    await tester.pump();
    expect(find.text('推荐'), findsNothing);
    expect(find.text('榜单'), findsNothing);
    expect(find.text('歌单'), findsNothing);

    online.setOnlineForTest(
      const OnlineState(enabled: true, acceptedAt: '', notice: ''),
    );
    await tester.pump();
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('榜单'), findsOneWidget);
    expect(find.text('歌单'), findsOneWidget);
  });

  testWidgets('sources page uses the secondary header with back action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var backs = 0;
    await tester.pumpWidget(
      _topBar(
        screen: ShellScreen.sources,
        onBack: () => backs++,
        canGoBack: true,
      ),
    );
    await tester.pump();
    expect(find.text('音源与账号'), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    expect(backs, 1);
  });
}
