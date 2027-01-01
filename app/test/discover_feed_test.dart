import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/discover/discover_mobile.dart';
import 'package:qilv/features/discover/discover_widgets.dart';
import 'package:qilv/theme/app_theme.dart';

void main() {
  testWidgets('playlist cards prefer provider display names over raw ids', (
    tester,
  ) async {
    final online =
        OnlineController(
            ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
          )
          ..sources = const [
            MusicSource(id: 'netease', name: '网易云音乐', search: true),
          ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ChangeNotifierProvider<OnlineController>.value(
          value: online,
          child: const Scaffold(
            body: SizedBox(
              width: 180,
              child: RemotePlaylistCard(
                playlist: RemotePlaylist(
                  id: 'p1',
                  name: '海风把夜晚吹慢',
                  source: 'netease',
                  creator: '栖岸',
                ),
                onTap: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('栖岸 · 网易云音乐'), findsOneWidget);
  });

  testWidgets(
    'mobile feed mixes recommended playlists and hot songs from all sources',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: DiscoverMobileFeed(
              recommendedSources: const [
                MusicSource(id: 'netease', name: '网易云音乐', search: true),
                MusicSource(id: 'qq', name: 'QQ 音乐', search: true),
              ],
              recommendedFilter: 'all',
              recommendedSourceLabel: '2 个来源',
              recommended: const [
                RemotePlaylist(
                  id: 'p1',
                  name: '为你推荐的歌单',
                  source: 'netease',
                  creator: '栖岸',
                ),
                RemotePlaylist(
                  id: 'p2',
                  name: '另一平台的歌单',
                  source: 'qq',
                  creator: '栖岸',
                ),
              ],
              recommendedLoading: false,
              recommendedError: '',
              onSelectRecommendedSource: (_) {},
              hotSources: const [
                MusicSource(id: 'netease', name: '网易云音乐', search: true),
                MusicSource(id: 'qq', name: 'QQ 音乐', search: true),
              ],
              hotFilter: 'all',
              hotSourceLabel: '2 个来源',
              hotSongs: const [
                RemoteTrack(
                  id: 'h1',
                  name: '热歌一',
                  artist: '歌手',
                  album: '',
                  source: 'netease',
                  duration: 200,
                ),
                RemoteTrack(
                  id: 'h2',
                  name: '热歌二',
                  artist: '另一歌手',
                  album: '',
                  source: 'qq',
                  duration: 180,
                ),
              ],
              hotLoading: false,
              hotError: '',
              hotSourceNames: const {'netease': '网易云音乐', 'qq': 'QQ 音乐'},
              onSelectHotSource: (_) {},
              onRefresh: () async {},
              onRefreshHot: () {},
              onRefreshRecommended: () {},
              onOpenPlaylist: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      final recommended = find.text('为你推荐');
      final hot = find.text('此刻热听');
      expect(recommended, findsOneWidget);
      expect(find.text('分类歌单'), findsOneWidget);
      expect(hot, findsOneWidget);
      expect(
        tester.getTopLeft(recommended).dy,
        lessThan(tester.getTopLeft(hot).dy),
      );
      expect(find.text('为你推荐的歌单'), findsOneWidget);
      expect(find.text('另一平台的歌单'), findsOneWidget);
      expect(find.text('同步歌词'), findsNothing);
      expect(find.text('全部'), findsNWidgets(2));
      expect(find.text('QQ 音乐'), findsNWidgets(2));
      expect(find.text('热歌一'), findsOneWidget);
      expect(find.text('热歌二'), findsOneWidget);
    },
  );
}

void _noop() {}
