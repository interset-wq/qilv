import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/features/shell/shell_navigation.dart';
import 'package:qilv/features/shell/topbar.dart';
import 'package:qilv/theme/app_theme.dart';

Widget _topBar({
  required ShellScreen screen,
  required VoidCallback onBack,
  bool canGoBack = false,
}) {
  void navigate(ShellScreen target, {bool root = false}) {}
  return MaterialApp(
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
