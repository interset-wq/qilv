import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/online/sources_page.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sources = [
  MusicSource(
    id: 'netease',
    name: '网易云音乐',
    search: true,
    capabilities: SourceCapability(
      id: 'netease',
      name: '网易云音乐',
      search: true,
      metadata: true,
      stream: true,
      download: true,
      lyrics: true,
      login: 'cookie-optional',
      region: '',
      rateLimit: '',
      authorization: '',
      notes: [],
    ),
  ),
  MusicSource(
    id: 'qq',
    name: 'QQ 音乐',
    search: true,
    capabilities: SourceCapability(
      id: 'qq',
      name: 'QQ 音乐',
      search: true,
      metadata: true,
      stream: true,
      download: true,
      lyrics: true,
      login: 'cookie-required-for-stream',
      region: '',
      rateLimit: '',
      authorization: '',
      notes: [],
    ),
  ),
  MusicSource(
    id: 'kugou',
    name: '酷狗音乐',
    search: true,
    capabilities: SourceCapability(
      id: 'kugou',
      name: '酷狗音乐',
      search: true,
      metadata: true,
      stream: true,
      download: true,
      lyrics: true,
      login: 'cookie-optional',
      region: '',
      rateLimit: '',
      authorization: '',
      notes: [],
    ),
  ),
];

void main() {
  testWidgets('source page toggles sources and adjusts priority', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final online = OnlineController(
      ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
    )..sources = _sources;
    await tester.pumpWidget(
      ChangeNotifierProvider<OnlineController>.value(
        value: online,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: SourcesPage()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('音源与账号'), findsOneWidget);
    expect(find.text('0 / 3 已启用 · 按优先级排序'), findsNothing);
    expect(find.text('3 / 3 已启用 · 按优先级排序'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(3));
    expect(find.textContaining('在线使用说明'), findsNothing);

    await tester.tap(find.byType(Switch).at(1));
    await tester.pump();
    expect(online.isSourceEnabled('qq'), isFalse);
    expect(online.activeSourceIds, ['netease', 'kugou']);
    expect(find.text('2 / 3 已启用 · 按优先级排序'), findsOneWidget);
    expect(find.text('已停用'), findsOneWidget);

    await tester.tap(find.byTooltip('降低优先级').first);
    await tester.pump();
    expect(online.orderedSources.map((source) => source.id), [
      'qq',
      'netease',
      'kugou',
    ]);
    expect(online.activeSourceIds, ['netease', 'kugou']);
  });
}
