import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/assistant_controller.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/project_info.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/core/update_checker.dart';
import 'package:qilv/features/settings/legal_document_page.dart';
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
        settingsCrossfadeKey: true,
        settingsVolumeNormalizationKey: false,
        settingsShowToolboxKey: false,
        settingsShowAssistantKey: true,
        settingsScanAllLibraryRootsKey: true,
        settingsAutoRefreshLibraryKey: false,
        settingsAutoSwitchPreviewSourceKey: false,
      });
      final controller = SettingsController();
      await controller.load();
      expect(controller.themeMode, ThemeMode.dark);
      expect(controller.restorePlaybackQueue, isFalse);
      expect(controller.crossfadeEnabled, isTrue);
      expect(controller.volumeNormalization, isFalse);
      expect(controller.showToolbox, isFalse);
      expect(controller.showAssistant, isTrue);
      expect(controller.scanAllLibraryRoots, isTrue);
      expect(controller.autoRefreshLibrary, isFalse);
      expect(controller.autoSwitchPreviewSource, isFalse);

      await controller.setThemeMode(ThemeMode.light);
      await controller.setRestorePlaybackQueue(true);
      await controller.setCrossfadeEnabled(false);
      await controller.setVolumeNormalization(true);
      await controller.setShowToolbox(true);
      await controller.setShowAssistant(false);
      await controller.setScanAllLibraryRoots(false);
      await controller.setAutoRefreshLibrary(true);
      await controller.setAutoSwitchPreviewSource(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(settingsThemeModeKey), 'light');
      expect(prefs.getBool(settingsRestoreQueueKey), isTrue);
      expect(prefs.getBool(settingsCrossfadeKey), isFalse);
      expect(prefs.getBool(settingsVolumeNormalizationKey), isTrue);
      expect(prefs.getBool(settingsShowToolboxKey), isTrue);
      expect(prefs.getBool(settingsShowAssistantKey), isFalse);
      expect(prefs.getBool(settingsScanAllLibraryRootsKey), isFalse);
      expect(prefs.getBool(settingsAutoRefreshLibraryKey), isTrue);
      expect(prefs.getBool(settingsAutoSwitchPreviewSourceKey), isTrue);
    },
  );

  testWidgets('settings page renders sections and updates theme mode', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = _FakeSettingsApiClient();
    final settings = SettingsController();
    await settings.load();
    final library = LibraryController(api);
    final online = OnlineController(api);
    final assistant = AssistantController(api);
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<AssistantController>.value(value: assistant),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const SettingsPage()),
      ),
    );
    await tester.pump();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('主题模式'), findsOneWidget);
    expect(find.text('播放与导航'), findsOneWidget);
    expect(find.text('曲库与扫描'), findsOneWidget);
    expect(find.text('在线与下载'), findsOneWidget);
    expect(find.text('栖律助手'), findsOneWidget);
    expect(find.text('工具与备份'), findsNothing);
    expect(find.text('工具箱与备份'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(find.text('显示工具箱'), findsNothing);
    expect(find.text('下载音质'), findsNothing);

    await tester.tap(find.text('深色'));
    await tester.pump();
    expect(settings.themeMode, ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(settingsThemeModeKey), 'dark');

    await tester.tap(find.text('播放与导航'));
    await tester.pumpAndSettle();
    expect(find.text('显示工具箱'), findsOneWidget);
    expect(find.text('显示栖律助手'), findsNothing);
    expect(find.text('统一音量'), findsOneWidget);
    expect(find.text('试听自动换源'), findsOneWidget);
    expect(settings.volumeNormalization, isTrue);
    await tester.tap(find.widgetWithText(SwitchListTile, '统一音量'));
    await tester.pump();
    expect(settings.volumeNormalization, isFalse);
    await settings.setVolumeNormalization(true);
    await tester.pump();
    expect(settings.autoSwitchPreviewSource, isTrue);
    await tester.tap(find.widgetWithText(SwitchListTile, '试听自动换源'));
    await tester.pump();
    expect(settings.autoSwitchPreviewSource, isFalse);
    await settings.setAutoSwitchPreviewSource(true);
    await tester.pump();
    await tester.tap(find.widgetWithText(SwitchListTile, '显示工具箱'));
    await tester.pump();
    expect(settings.showToolbox, isFalse);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('工具箱与备份'), findsNothing);
    await settings.setShowToolbox(true);
    await tester.pump();
    expect(find.text('工具箱与备份'), findsOneWidget);

    await tester.tap(find.text('曲库与扫描'));
    await tester.pumpAndSettle();
    expect(find.text('音乐曲库'), findsOneWidget);
    expect(find.text('扫描所有库目录'), findsOneWidget);
    expect(find.text('回到应用时自动刷新曲库'), findsOneWidget);
    expect(find.text('重新扫描曲库'), findsOneWidget);
    await tester.tap(find.widgetWithText(SwitchListTile, '扫描所有库目录'));
    await tester.pump();
    expect(settings.scanAllLibraryRoots, isTrue);
    await settings.setScanAllLibraryRoots(false);
    await tester.pump();
    expect(settings.autoRefreshLibrary, isTrue);
    await tester.tap(find.widgetWithText(SwitchListTile, '回到应用时自动刷新曲库'));
    await tester.pump();
    expect(settings.autoRefreshLibrary, isFalse);
    await settings.setAutoRefreshLibrary(true);
    await tester.pump();
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('在线与下载'));
    await tester.pumpAndSettle();
    expect(find.text('管理音源与账号'), findsOneWidget);
    expect(find.text('下载音质'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('栖律助手'));
    await tester.pumpAndSettle();
    expect(find.text('启用栖律助手'), findsOneWidget);
    expect(find.text('API 地址'), findsOneWidget);
    expect(find.text('模型'), findsOneWidget);
    expect(settings.showAssistant, isFalse);
    await tester.tap(find.widgetWithText(SwitchListTile, '启用栖律助手'));
    await tester.pump();
    expect(settings.showAssistant, isTrue);
    await tester.enterText(
      find.byType(TextField).at(0),
      'https://example.com/v1',
    );
    await tester.enterText(find.byType(TextField).at(1), 'gpt-test');
    await tester.enterText(find.byType(TextField).at(2), 'sk-test');
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(assistant.baseUrl, 'https://example.com/v1');
    expect(assistant.model, 'gpt-test');
    expect(assistant.apiKey, 'sk-test');
    expect(assistant.hasApiKey, isTrue);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    var openedToolbox = 0;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<AssistantController>.value(value: assistant),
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
    await tester.tap(find.text('工具箱与备份'));
    await tester.pump();
    expect(openedToolbox, 1);
  });

  testWidgets('settings page exposes project links, licenses and updates', (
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
    final opened = <Uri>[];
    var updateChecks = 0;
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
        child: MaterialApp(
          theme: AppTheme.light(),
          home: SettingsPage(
            versionLoader: () async =>
                const ProjectVersion(version: '3.0.0', buildNumber: '18'),
            openExternalUrl: (uri) async {
              opened.add(uri);
              return true;
            },
            updateChecker: (current) async {
              updateChecks++;
              return const UpdateCheckResult(
                currentVersion: '3.0.0',
                latestVersion: '3.1.0',
                hasUpdate: true,
                releaseUrl:
                    'https://github.com/interset-wq/qilv/releases/tag/v3.1.0',
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('GitHub 仓库'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('v3.0.0 (18)'), findsOneWidget);
    expect(find.text('问题反馈'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('开源许可证'), findsOneWidget);
    expect(find.text('依赖许可证'), findsOneWidget);

    await tester.ensureVisible(find.text('GitHub 仓库'));
    await tester.pump();
    await tester.tap(find.text('GitHub 仓库'));
    await tester.pump();
    expect(opened.last.toString(), qilvRepositoryUrl);

    await tester.scrollUntilVisible(
      find.text('检查更新'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('检查更新'));
    await tester.pump();
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(updateChecks, 1);
    expect(find.text('发现新版本'), findsOneWidget);
    await tester.tap(find.text('前往下载'));
    await tester.pumpAndSettle();
    expect(
      opened.last.toString(),
      'https://github.com/interset-wq/qilv/releases/tag/v3.1.0',
    );

    await tester.scrollUntilVisible(
      find.text('开源许可证'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('开源许可证'));
    await tester.pump();
    await tester.tap(find.text('开源许可证'));
    await tester.pumpAndSettle();
    expect(find.byType(LegalDocumentPage), findsOneWidget);
    expect(
      find.textContaining('GNU AFFERO GENERAL PUBLIC LICENSE'),
      findsOneWidget,
    );
  });
}
