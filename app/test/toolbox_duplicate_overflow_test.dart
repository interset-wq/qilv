import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/toolbox/toolbox_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _DuplicateApi extends ApiClient {
  _DuplicateApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<List<List<LocalTrack>>> duplicates() async => const [
    [
      LocalTrack(
        path: '/storage/emulated/0/Music/一个非常非常长的目录名称/歌手 - 一首名字很长很长很长的歌曲.mp3',
        title: '一首名字很长很长很长的歌曲',
        artist: '歌手',
        album: '专辑',
        format: 'mp3',
        size: 5 * 1024 * 1024,
        duration: 240,
        favorite: false,
      ),
      LocalTrack(
        path: '/storage/emulated/0/Download/重复文件/相同歌曲副本.flac',
        title: '一首名字很长很长很长的歌曲',
        artist: '歌手',
        album: '专辑',
        format: 'flac',
        size: 30 * 1024 * 1024,
        duration: 240,
        favorite: false,
      ),
    ],
  ];
}

void main() {
  testWidgets('toolbox duplicate section lays out on narrow phones', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _DuplicateApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(
            value: LibraryController(api),
          ),
          ChangeNotifierProvider<OnlineController>.value(
            value: OnlineController(api),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: ToolboxPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('相似候选 · 2 个文件'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('疑似重复曲目'), findsOneWidget);
    expect(find.text('相似候选 · 2 个文件'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
