import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/assistant_controller.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/features/shell/app_shell.dart';
import 'package:qilv/theme/app_theme.dart';

class _RefreshApi extends ApiClient {
  _RefreshApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  int scanCalls = 0;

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
  Future<int> scan(String path) async {
    scanCalls++;
    return 0;
  }
}

Widget _app(SettingsController settings, _RefreshApi api) {
  final library = LibraryController(api);
  return MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<SettingsController>.value(value: settings),
      ChangeNotifierProvider<LibraryController>.value(value: library),
      ChangeNotifierProvider<OnlineController>.value(
        value: OnlineController(api),
      ),
      ChangeNotifierProvider<AssistantController>.value(
        value: AssistantController(api),
      ),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
  );
}

void main() {
  testWidgets('app resume refreshes the library when enabled', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final api = _RefreshApi();
    final settings = SettingsController()..autoRefreshLibrary = true;
    await tester.pumpWidget(_app(settings, api));
    await tester.pump();
    expect(api.scanCalls, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(api.scanCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(api.scanCalls, 1);
  });

  testWidgets('app resume skips refresh when disabled', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final api = _RefreshApi();
    final settings = SettingsController()..autoRefreshLibrary = false;
    await tester.pumpWidget(_app(settings, api));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(api.scanCalls, 0);
  });
}
