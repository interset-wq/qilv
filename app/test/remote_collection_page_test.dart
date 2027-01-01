import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/online/collection_batch_page.dart';
import 'package:qilv/features/online/collection_format.dart';
import 'package:qilv/features/online/remote_collection_page.dart';
import 'package:qilv/theme/app_theme.dart';

void main() {
  testWidgets('remote collection page renders immersive detail and songs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final online = OnlineController(
      ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<OnlineController>.value(
          value: online,
          child: RemoteCollectionPage(
            playlist: MusicPlaylist.fromRemotePlaylist(
              const RemotePlaylist(
                id: 'p1',
                name: '测试歌单',
                source: 'netease',
                creator: '栖岸',
                trackCount: 2,
                playCount: 123456,
                description: '用于验证全屏歌单详情页。',
              ),
            ),
            initialTracks: const [
              RemoteTrack(
                id: 't1',
                name: '第一首歌',
                artist: '歌手甲',
                album: '专辑甲',
                source: 'netease',
                duration: 200,
              ),
              RemoteTrack(
                id: 't2',
                name: '第二首歌',
                artist: '歌手乙',
                album: '专辑乙',
                source: 'netease',
                duration: 180,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('歌单'), findsOneWidget);
    expect(find.text('测试歌单'), findsOneWidget);
    expect(find.text('栖岸'), findsOneWidget);
    expect(find.text('播放 12.3万'), findsOneWidget);
    expect(find.text('播放全部（2）'), findsOneWidget);
    expect(find.byTooltip('批量操作'), findsOneWidget);
    expect(find.text('批量操作'), findsNothing);
    expect(find.text('入队'), findsNothing);
    expect(find.text('第一首歌'), findsOneWidget);
    expect(find.text('第二首歌'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(find.byTooltip('批量操作'));
    await tester.pumpAndSettle();
    expect(find.byType(CollectionBatchPage), findsOneWidget);
    expect(find.text('全选'), findsOneWidget);
    expect(find.text('已选择 0 / 2 首'), findsOneWidget);
    expect(find.text('请先勾选要操作的曲目'), findsOneWidget);
    expect(find.text('第一首歌'), findsOneWidget);
    expect(find.text('第二首歌'), findsOneWidget);
  });

  testWidgets('batch page only enables actions for checked tracks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<OnlineController>.value(
          value: OnlineController(
            ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
          ),
          child: CollectionBatchPage(
            playlist: MusicPlaylist.fromRemotePlaylist(
              const RemotePlaylist(id: 'p1', name: '批量歌单', source: 'netease'),
            ),
            songs: const [
              RemoteTrack(
                id: 't1',
                name: '第一首',
                artist: '歌手甲',
                album: '',
                source: 'netease',
                duration: 200,
              ),
              RemoteTrack(
                id: 't2',
                name: '第二首',
                artist: '歌手乙',
                album: '',
                source: 'netease',
                duration: 180,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('已选择 0 / 2 首'), findsOneWidget);
    expect(find.text('请先勾选要操作的曲目'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '入队'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    final selectAll = tester.widget<Checkbox>(find.byType(Checkbox).first);
    expect(selectAll.tristate, isTrue);
    expect(selectAll.value, isNull);
    expect(find.text('已选择 1 / 2 首'), findsOneWidget);
    expect(find.text('将对已勾选的 1 首曲目执行操作'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '入队'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('全选'));
    await tester.pump();
    expect(find.text('已选择 2 / 2 首'), findsOneWidget);
  });

  testWidgets('remote collection search filters tracks', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<OnlineController>.value(
          value: OnlineController(
            ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
          ),
          child: RemoteCollectionPage(
            playlist: MusicPlaylist.fromRemotePlaylist(
              const RemotePlaylist(id: 'p3', name: '搜索歌单', source: 'netease'),
            ),
            initialTracks: const [
              RemoteTrack(
                id: 't1',
                name: '第一首歌',
                artist: '歌手甲',
                album: '专辑甲',
                source: 'netease',
                duration: 200,
              ),
              RemoteTrack(
                id: 't2',
                name: '第二首歌',
                artist: '歌手乙',
                album: '专辑乙',
                source: 'netease',
                duration: 180,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scaffold && widget.resizeToAvoidBottomInset == false,
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('搜索歌单曲目'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '第二首');
    await tester.pump();
    expect(find.text('第一首歌'), findsNothing);
    expect(find.text('第二首歌'), findsOneWidget);
    expect(find.text('播放全部（2）'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(find.text('第一首歌'), findsOneWidget);
    expect(find.text('播放全部（2）'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '第二首');
    await tester.pump();
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('第一首歌'), findsOneWidget);
    expect(find.text('第二首歌'), findsOneWidget);
  });

  testWidgets('long playlist description can expand and collapse', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const longDescription =
        '这是一段比较长的歌单简介，用来验证默认折叠为三行后可以展开查看全部内容，'
        '并且再次点击可以收起，确保歌单说明不会被截断而无法阅读。'
        '这里继续补充更多文字，让它一定超过三行的显示范围，方便测试展开与收起按钮。';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<OnlineController>.value(
          value: OnlineController(
            ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
          ),
          child: RemoteCollectionPage(
            playlist: MusicPlaylist.fromRemotePlaylist(
              const RemotePlaylist(
                id: 'p2',
                name: '长简介歌单',
                source: 'netease',
                description: longDescription,
              ),
            ),
            initialTracks: const [
              RemoteTrack(
                id: 't1',
                name: '歌曲',
                artist: '歌手',
                album: '专辑',
                source: 'netease',
                duration: 180,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('展开全文'), findsOneWidget);
    await tester.tap(find.text('展开全文'));
    await tester.pump();
    expect(find.text('收起'), findsOneWidget);
    final text = tester.widget<Text>(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == longDescription,
      ),
    );
    expect(text.maxLines, isNull);
    await tester.tap(find.text('收起'));
    await tester.pump();
    expect(find.text('展开全文'), findsOneWidget);
  });

  test('play counts use compact readable units', () {
    expect(formatCompactCount(0), '0');
    expect(formatCompactCount(999), '999');
    expect(formatCompactCount(1200), '1200');
    expect(formatCompactCount(10000), '1万');
    expect(formatCompactCount(123456), '12.3万');
    expect(formatCompactCount(100000000), '1亿');
  });

  testWidgets('ranking opens in the shared full-screen collection detail', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final online = OnlineController(
      ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<OnlineController>.value(
          value: online,
          child: RemoteCollectionPage(
            playlist: MusicPlaylist.fromTopList(
              const RemoteTopList(
                id: 'top1',
                name: '飙升榜',
                source: 'netease',
                updateFrequency: '每日更新',
                trackCount: 1,
                playCount: 9000,
                description: '热度上升最快的歌曲。',
              ),
            ),
            initialTracks: const [
              RemoteTrack(
                id: 'r1',
                name: '榜单歌曲',
                artist: '歌手',
                album: '专辑',
                source: 'netease',
                duration: 200,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('榜单'), findsOneWidget);
    expect(find.text('飙升榜'), findsOneWidget);
    expect(find.text('每日更新'), findsOneWidget);
    expect(find.text('榜单歌曲'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });
}
