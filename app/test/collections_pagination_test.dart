import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/online/collections_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _PagedCollectionsApi extends ApiClient {
  _PagedCollectionsApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final List<int> requestedPages = [];

  @override
  Future<List<PlaylistCategory>> sourcePlaylistCategories(
    String source, {
    String cookie = '',
    bool refresh = false,
  }) async => const [
    PlaylistCategory(id: 'all', name: '全部', source: 'mock', count: 35),
  ];

  @override
  Future<List<RemotePlaylist>> sourceCategoryPlaylists(
    String source, {
    String categoryId = '',
    int page = 1,
    int limit = 30,
    String cookie = '',
    bool refresh = false,
  }) async {
    requestedPages.add(page);
    if (page == 1) {
      return [
        for (var i = 0; i < 30; i++)
          RemotePlaylist(
            id: 'p$i',
            name: '歌单 $i',
            source: 'mock',
            trackCount: 10,
          ),
      ];
    }
    if (page == 2) {
      return [
        for (var i = 30; i < 35; i++)
          RemotePlaylist(
            id: 'p$i',
            name: '歌单 $i',
            source: 'mock',
            trackCount: 10,
          ),
      ];
    }
    return const [];
  }
}

void main() {
  testWidgets('online collections loads additional playlist pages', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _PagedCollectionsApi();
    const capability = SourceCapability(
      id: 'mock',
      name: 'Mock',
      search: true,
      metadata: true,
      stream: true,
      download: true,
      lyrics: true,
      login: 'none',
      region: '',
      rateLimit: '',
      authorization: '',
      notes: [],
      category: true,
    );
    final online = OnlineController(api)
      ..sources = const [
        MusicSource(
          id: 'mock',
          name: 'Mock',
          search: true,
          capabilities: capability,
        ),
      ]
      ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: CollectionsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.requestedPages, [1]);
    expect(find.text('歌单 0'), findsOneWidget);
    expect(find.text('歌单 34'), findsNothing);

    await tester.dragUntilVisible(
      find.text('歌单 34'),
      find.byType(Scrollable).first,
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    expect(api.requestedPages, [1, 2]);
    expect(find.text('歌单 34'), findsOneWidget);
    expect(find.text('已加载全部 35 个歌单'), findsOneWidget);
  });
}
