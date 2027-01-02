import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/assistant_controller.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/features/shell/app_shell.dart';
import 'package:qilv/theme/app_theme.dart';

void main() {
  testWidgets(
    'assistant composer stays above IME while bottom controls stay behind it',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
      final settings = SettingsController()..showAssistant = true;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<SettingsController>.value(value: settings),
            ChangeNotifierProvider<LibraryController>.value(
              value: LibraryController(api),
            ),
            ChangeNotifierProvider<OnlineController>.value(
              value: OnlineController(api),
            ),
            ChangeNotifierProvider<AssistantController>.value(
              value: AssistantController(api)..apiKey = 'sk-test',
            ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('助手'));
      await tester.pumpAndSettle();

      final composer = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            (widget.decoration?.hintText ?? '').contains('说说你现在想听什么'),
      );
      expect(composer, findsOneWidget);
      final nav = find.text('设置');
      final navBefore = tester.getCenter(nav);
      final composerBottomBefore = tester.getBottomLeft(composer).dy;

      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();

      expect(tester.getCenter(nav), navBefore);
      expect(tester.getBottomLeft(composer).dy, lessThanOrEqualTo(900 - 320));
      expect(tester.getBottomLeft(composer).dy, lessThan(composerBottomBefore));
    },
  );
}
