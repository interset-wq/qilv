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

Widget _app(SettingsController settings, {String assistantApiKey = ''}) {
  final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
  return MultiProvider(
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
        value: AssistantController(api)..apiKey = assistantApiKey,
      ),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
  );
}

void main() {
  testWidgets('hidden toolbox and assistant tabs are removed from mobile nav', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = SettingsController()
      ..showToolbox = false
      ..showAssistant = false;
    await tester.pumpWidget(_app(settings, assistantApiKey: 'sk-test'));
    await tester.pump();
    expect(find.text('曲库'), findsWidgets);
    expect(find.text('发现'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('工具箱'), findsNothing);
    expect(find.text('助手'), findsNothing);
  });

  testWidgets(
    'hidden toolbox and assistant tabs are removed from desktop nav',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = SettingsController()
        ..showToolbox = false
        ..showAssistant = false;
      await tester.pumpWidget(_app(settings, assistantApiKey: 'sk-test'));
      await tester.pump();
      expect(find.text('曲库'), findsWidgets);
      expect(find.text('发现'), findsOneWidget);
      expect(find.text('工具箱'), findsNothing);
      expect(find.text('栖律助手'), findsNothing);
    },
  );

  testWidgets('assistant tab requires both opt-in and an API key', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(SettingsController()));
    await tester.pump();
    expect(find.text('助手'), findsNothing);

    await tester.pumpWidget(_app(SettingsController()..showAssistant = true));
    await tester.pump();
    expect(find.text('助手'), findsNothing);

    await tester.pumpWidget(
      _app(SettingsController()..showAssistant = true, assistantApiKey: 'sk'),
    );
    await tester.pump();
    expect(find.text('助手'), findsOneWidget);

    await tester.pumpWidget(
      _app(SettingsController()..showAssistant = false, assistantApiKey: 'sk'),
    );
    await tester.pump();
    expect(find.text('助手'), findsNothing);
  });

  testWidgets('bottom nav highlights exactly one visible tab while switching', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(SettingsController()));
    await tester.pump();
    await tester.pump();
    final nav = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == '主导航',
    );
    final primary = Theme.of(tester.element(nav)).colorScheme.primaryContainer;
    void expectSingleHighlight() {
      final containers = tester.widgetList<Container>(
        find.descendant(of: nav, matching: find.byType(Container)),
      );
      final highlighted = containers
          .where(
            (container) =>
                container.decoration is BoxDecoration &&
                (container.decoration as BoxDecoration).color == primary,
          )
          .length;
      expect(highlighted, 1);
    }

    expect(
      find.descendant(of: nav, matching: find.byType(AnimatedContainer)),
      findsNothing,
    );
    expectSingleHighlight();
    await tester.tap(find.descendant(of: nav, matching: find.text('工具箱')));
    await tester.pump();
    expectSingleHighlight();
    await tester.pump(const Duration(milliseconds: 90));
    expectSingleHighlight();
    await tester.pumpAndSettle();
    expectSingleHighlight();
  });
}
