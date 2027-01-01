import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/features/settings/settings_page.dart';
import 'package:qilv/features/shell/shell_navigation.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSettingsApiClient extends ApiClient {
  _FakeSettingsApiClient()
    : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<Map<String, dynamic>> librarySummary() async => const {
    'trackCount': 300,
    'favoriteCount': 4,
    'rootCount': 1,
  };

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => const [];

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
  Future<int> scan(String path) async => 0;
}

void main() {
  test('settings is the fifth primary bottom tab', () {
    expect(ShellScreen.settings.isPrimary, isTrue);
    expect(ShellScreen.settings.primaryIndex, 4);
    expect(ShellScreen.settings.label, '设置');
  });

  test(
    'settings controller loads and persists appearance and playback',
    () async {
      SharedPreferences.setMockInitialValues({
        settingsThemeModeKey: 'dark',
        settingsRestoreQueueKey: false,
        settingsShowToolboxKey: false,
        settingsShowAssistantKey: true,
      });
      final controller = SettingsController();
      await controller.load();
      expect(controller.themeMode, ThemeMode.dark);
      expect(controller.restorePlaybackQueue, isFalse);
      expect(controller.showToolbox, isFalse);
      expect(controller.showAssistant, isTrue);

      await controller.setThemeMode(ThemeMode.light);
      await controller.setRestorePlaybackQueue(true);
      await controller.setShowToolbox(true);
      await controller.setShowAssistant(false);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(settingsThemeModeKey), 'light');
      expect(prefs.getBool(settingsRestoreQueueKey), isTrue);
      expect(prefs.getBool(settingsShowToolboxKey), isTrue);
      expect(prefs.getBool(settingsShowAssistantKey), isFalse);
    },
  );

  testWidgets('settings page renders sections and updates theme mode', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final api = _FakeSettingsApiClient();
    final settings = SettingsController();
    await settings.load();
    final library = LibraryController(api);
    final online = OnlineController(api);
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const SettingsPage()),
      ),
    );
    await tester.pump();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('主题模式'), findsOneWidget);
    expect(find.text('显示工具箱'), findsOneWidget);
    expect(find.text('显示栖律助手'), findsOneWidget);
    expect(find.text('音乐曲库'), findsOneWidget);
    expect(find.text('重新扫描曲库'), findsOneWidget);
    expect(find.text('管理音源与账号'), findsOneWidget);
    expect(find.text('工具箱与备份'), findsOneWidget);
    expect(find.text('栖律 QILV'), findsOneWidget);

    await tester.tap(find.text('深色'));
    await tester.pump();
    expect(settings.themeMode, ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(settingsThemeModeKey), 'dark');

    await tester.tap(find.widgetWithText(SwitchListTile, '显示工具箱'));
    await tester.pump();
    expect(settings.showToolbox, isFalse);
    expect(find.text('工具箱与备份'), findsNothing);
    await settings.setShowToolbox(true);
    await tester.pump();

    var openedToolbox = 0;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: SettingsPage(
            embedded: true,
            onOpenToolbox: () => openedToolbox++,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('返回'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('工具箱与备份'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('工具箱与备份'));
    await tester.pump();
    expect(openedToolbox, 1);
  });
}
