import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/online_controller.dart';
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
                playCount: 1200,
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
    expect(find.text('2 首'), findsNWidgets(2));
    expect(find.text('播放全部'), findsOneWidget);
    expect(find.text('入队'), findsOneWidget);
    expect(find.text('导入'), findsOneWidget);
    expect(find.text('下载'), findsOneWidget);
    expect(find.text('第一首歌'), findsOneWidget);
    expect(find.text('第二首歌'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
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
