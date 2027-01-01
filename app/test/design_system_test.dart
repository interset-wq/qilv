import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/discover/discover_widgets.dart';
import 'package:qilv/features/library/library_overview.dart';
import 'package:qilv/features/shared/qilv_layout.dart';
import 'package:qilv/features/shared/source_logo.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:qilv/theme/qilv_art.dart';

void main() {
  test('local source logo resolves to the transparent qilv brand mark', () {
    expect(sourceLogoAsset('local'), 'assets/brand/qilv-mark-transparent.svg');
    expect(sourceLogoAsset('本地'), 'assets/brand/qilv-mark-transparent.svg');
    expect(sourceLogoAsset('netease'), 'assets/icons/sources/netease.svg');
  });

  test('light and dark themes mirror the design tokens', () {
    final light = AppTheme.light();
    expect(light.scaffoldBackgroundColor, QilvColors.canvas);
    expect(light.colorScheme.surface, Colors.white);
    expect(light.colorScheme.primary, QilvColors.jadeDark);
    expect(light.colorScheme.secondary, QilvColors.jade);
    expect(light.dividerColor, QilvColors.line);
    expect(light.cardTheme.color, Colors.white);
    expect(light.navigationBarTheme.backgroundColor, Colors.white);
    expect(
      light.filledButtonTheme.style?.backgroundColor?.resolve({}),
      QilvColors.jade,
    );

    final dark = AppTheme.dark();
    expect(dark.scaffoldBackgroundColor, const Color(0xFF101A26));
    expect(dark.colorScheme.surface, const Color(0xFF182534));
    expect(dark.colorScheme.brightness, Brightness.dark);
  });

  testWidgets('groove art and cover tiles render decorative sizes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Row(
            children: [
              GrooveArt(size: 120),
              QilvCoverTile(seed: 'track-a', size: 48),
              QilvCoverTile(seed: 3, size: 36),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(GrooveArt), findsOneWidget);
    expect(find.byType(QilvCoverTile), findsNWidgets(2));
    expect(tester.getSize(find.byType(GrooveArt)), const Size(120, 120));
    expect(find.byType(ExcludeSemantics), findsWidgets);
  });

  testWidgets('library overview widgets expose design copy and actions', (
    tester,
  ) async {
    var played = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const LibraryWelcome(subtitle: '2 个音乐文件夹 · 128 首曲目'),
                LibraryFeatureStrip(
                  eyebrow: '为今天挑一张',
                  title: '周日午后',
                  description: '来自你的本地歌单。',
                  stats: const [('128', '首曲目'), ('24', '首收藏')],
                  actionLabel: '播放歌单',
                  actionIcon: Icons.play_arrow_rounded,
                  onAction: () => played++,
                ),
                const LibraryStatsRow(
                  trackCount: 128,
                  favoriteCount: 24,
                  playlistCount: 6,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('已经安顿好。'), findsOneWidget);
    expect(find.text('周日午后'), findsOneWidget);
    expect(find.text('128 首曲目'), findsOneWidget);
    expect(find.text('24 首收藏'), findsOneWidget);
    expect(find.text('全部曲目'), findsOneWidget);
    expect(find.text('6 个'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '播放歌单'));
    await tester.pump();
    expect(played, 1);
  });

  testWidgets('page header stacks actions on narrow widths', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: QilvPageHeader(
            eyebrow: '走出熟悉的旋律',
            title: '去别处听听。',
            subtitle: '跨音源搜歌，也看看此刻正在发生什么。',
            trailing: OutlinedButton(
              onPressed: () {},
              child: const Text('音源设置'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('去别处听听。'), findsOneWidget);
    expect(find.text('音源设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'discover search panel renders at phone width and toggles sources',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final query = TextEditingController();
      var selected = {'netease'};
      var searched = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return SingleChildScrollView(
                  child: DiscoverSearchPanel(
                    query: query,
                    searching: false,
                    onSearch: () => searched++,
                    searchKind: SearchKind.song,
                    onSearchKindChanged: (_) {},
                    recentQueries: const ['潮汐之间'],
                    onPickRecent: (value) => query.text = value,
                    sources: const [
                      MusicSource(id: 'netease', name: '网易云音乐', search: true),
                      MusicSource(id: 'qq', name: 'QQ 音乐', search: true),
                    ],
                    selectedSourceIds: selected,
                    onToggleSource: (id, value) {
                      setState(() {
                        selected = {...selected};
                        if (value) {
                          selected.add(id);
                        } else {
                          selected.remove(id);
                        }
                      });
                    },
                    compact: true,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('网易云音乐'), findsOneWidget);
      expect(find.text('潮汐之间'), findsOneWidget);
      expect(find.text('单曲'), findsOneWidget);
      expect(find.text('歌单'), findsOneWidget);
      expect(find.text('专辑'), findsOneWidget);

      await tester.tap(find.text('搜索'));
      await tester.pump();
      expect(searched, 1);

      await tester.tap(find.text('QQ 音乐'));
      await tester.pump();
      expect(selected, contains('qq'));
      query.dispose();
    },
  );

  testWidgets('remote track and playlist cards expose metadata', (
    tester,
  ) async {
    var opened = 0;
    const track = RemoteTrack(
      id: 't1',
      name: '潮汐之间',
      artist: '林屿',
      album: '海岸线',
      source: 'netease',
      duration: 252,
      isVip: true,
    );
    const playlist = RemotePlaylist(
      id: 'p1',
      name: '海风把夜晚吹慢',
      source: 'netease',
      creator: '栖岸',
      trackCount: 36,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              RemoteTrackRow(track: track, onTap: () => opened++),
              SizedBox(
                width: 160,
                child: RemotePlaylistCard(
                  playlist: playlist,
                  onTap: () => opened++,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('潮汐之间'), findsOneWidget);
    expect(find.text('林屿 · 海岸线'), findsOneWidget);
    expect(find.text('VIP'), findsOneWidget);
    expect(find.text('海风把夜晚吹慢'), findsOneWidget);
    expect(find.text('栖岸 · netease'), findsOneWidget);

    await tester.tap(find.text('潮汐之间'));
    await tester.tap(find.text('海风把夜晚吹慢'));
    await tester.pump();
    expect(opened, 2);
  });
}
