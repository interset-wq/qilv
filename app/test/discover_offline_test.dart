import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/discovery_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/discover/discover_offline.dart';
import 'package:qilv/features/discover/discover_page.dart';
import 'package:qilv/theme/app_theme.dart';

void main() {
  const sources = [
    MusicSource(id: 'netease', name: '网易云音乐', search: true),
    MusicSource(id: 'qq', name: 'QQ 音乐', search: true),
    MusicSource(id: 'bilibili', name: 'Bilibili', search: true),
  ];

  testWidgets('offline discover view fills the page with onboarding content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var enabled = 0;
    var managed = 0;
    var openedLibrary = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: DiscoverOfflineView(
            sources: sources,
            compact: true,
            onEnable: () => enabled++,
            onManageSources: () => managed++,
            onOpenLibrary: () => openedLibrary++,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('开启在线功能，发现更多好音乐'), findsOneWidget);
    expect(find.text('开启后你可以'), findsOneWidget);
    expect(find.text('跨音源搜索'), findsOneWidget);
    expect(find.text('此刻热听与榜单'), findsOneWidget);
    expect(find.text('支持在线发现的音源'), findsOneWidget);
    expect(find.text('3 个可用'), findsOneWidget);
    expect(find.text('网易云音乐'), findsOneWidget);
    expect(find.text('本地曲库不受影响'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);

    await tester.tap(find.text('查看说明并开启'));
    await tester.pump();
    expect(enabled, 1);
    await tester.tap(find.text('管理音源与账号'));
    await tester.pump();
    expect(managed, 1);
    await tester.scrollUntilVisible(
      find.text('前往本地曲库'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('前往本地曲库'));
    await tester.pump();
    expect(openedLibrary, 1);
  });

  testWidgets(
    'disabled discover tab shows full offline home instead of blank feed',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
      final online = OnlineController(api)..sources = sources;
      final discovery = DiscoveryController(api);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OnlineController>.value(value: online),
            ChangeNotifierProvider<DiscoveryController>.value(value: discovery),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: DiscoverPage()),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('开启在线功能，发现更多好音乐'), findsOneWidget);
      expect(find.text('开启后你可以'), findsOneWidget);
      expect(find.text('支持在线发现的音源'), findsOneWidget);
      expect(find.text('此刻热听'), findsNothing);
      expect(find.text('为你推荐'), findsNothing);
      expect(find.text('搜索歌曲，或粘贴分享链接'), findsNothing);
      expect(find.text('去别处听听。'), findsNothing);

      await tester.tap(find.text('查看说明并开启'));
      await tester.pumpAndSettle();
      expect(find.text('开启在线播放与下载'), findsOneWidget);
      expect(find.textContaining('在线搜索使用 music-lib'), findsOneWidget);
    },
  );

  testWidgets('disabled desktop discover hides page header and search panel', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    final online = OnlineController(api)..sources = sources;
    final discovery = DiscoveryController(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<OnlineController>.value(value: online),
          ChangeNotifierProvider<DiscoveryController>.value(value: discovery),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: DiscoverPage()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('开启在线功能，发现更多好音乐'), findsOneWidget);
    expect(find.text('去别处听听。'), findsNothing);
    expect(find.text('搜索歌名、歌手或专辑，或粘贴分享链接'), findsNothing);
    expect(find.text('搜索类型'), findsNothing);
  });
}
