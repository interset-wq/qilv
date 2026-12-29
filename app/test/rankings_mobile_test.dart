import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/online/rankings_mobile.dart';
import 'package:qilv/theme/app_theme.dart';

void main() {
  testWidgets('mobile rankings shows vertical cards with song previews', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    RemoteTopList? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MobileRankingsView(
            sources: const [],
            selectedSource: 'netease',
            topLists: const [
              RemoteTopList(
                id: 'top1',
                name: '飙升榜',
                source: 'netease',
                updateFrequency: '每日更新',
                trackCount: 100,
              ),
              RemoteTopList(
                id: 'top2',
                name: '新歌榜',
                source: 'netease',
                updateFrequency: '刚刚更新',
                trackCount: 100,
              ),
            ],
            loadingLists: false,
            error: null,
            enabled: true,
            onEnable: () {},
            onSelectSource: (_) {},
            onRefresh: () async {},
            onOpenList: (item) => opened = item,
            previews: const {
              'top1': [
                RemoteTrack(
                  id: 's1',
                  name: '第一首',
                  artist: '歌手甲',
                  album: '',
                  source: 'netease',
                  duration: 200,
                ),
              ],
            },
            loadingPreviews: const {'top2'},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('热门榜单'), findsOneWidget);
    expect(find.text('飙升榜'), findsOneWidget);
    expect(find.text('新歌榜'), findsOneWidget);
    expect(find.text('第一首 - 歌手甲'), findsOneWidget);
    await tester.tap(find.text('飙升榜'));
    await tester.pump();
    expect(opened?.id, 'top1');
  });
}
