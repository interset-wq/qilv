import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/library/library_mobile.dart';
import 'package:qilv/features/shell/shell_navigation.dart';
import 'package:qilv/theme/app_theme.dart';

class _CurrentTrackPlayer extends ChangeNotifier implements PlayerController {
  _CurrentTrackPlayer(this.current);

  @override
  final LocalTrack? current;

  @override
  List<LocalTrack> get queue => [?current];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _tracks = [
  LocalTrack(
    path: '/music/1.flac',
    title: '第一首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/2.flac',
    title: '第二首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/3.flac',
    title: '第三首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/4.flac',
    title: '第四首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/5.flac',
    title: '第五首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/6.flac',
    title: '第六首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/7.flac',
    title: '第七首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/8.flac',
    title: '第八首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/9.flac',
    title: '第九首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/10.flac',
    title: '第十首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/11.flac',
    title: '第十一首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/12.flac',
    title: '第十二首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/13.flac',
    title: '第十三首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/14.flac',
    title: '第十四首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/15.flac',
    title: '第十五首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/16.flac',
    title: '第十六首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/17.flac',
    title: '第十七首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/18.flac',
    title: '第十八首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/19.flac',
    title: '第十九首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/20.flac',
    title: '第二十首',
    artist: '歌手',
    album: '专辑',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
];

void main() {
  testWidgets('mobile local song list exposes a locate FAB', (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    final library = LibraryController(api)..tracks = _tracks;
    final search = TextEditingController();
    addTearDown(search.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(
            value: _CurrentTrackPlayer(_tracks[9]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MobileLibraryView(
              library: library,
              section: LibrarySection.songs,
              search: search,
              onScan: () {},
              onCancelScan: () {},
              onAddFolder: () {},
              onCreatePlaylist: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byTooltip('定位当前播放'), findsOneWidget);
    expect(find.text('第十首'), findsNothing);
    await tester.tap(find.byTooltip('定位当前播放'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('第十首'), findsOneWidget);
  });

  testWidgets('locate FAB returns to the active track from the list bottom', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(380, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    final tracks = [
      for (var i = 1; i <= 30; i++)
        LocalTrack(
          path: '/music/$i.flac',
          title: '歌曲$i',
          artist: '歌手',
          album: '专辑',
          format: 'flac',
          size: 1024,
          duration: 200,
          favorite: false,
        ),
    ];
    final library = LibraryController(api)..tracks = tracks;
    final search = TextEditingController();
    addTearDown(search.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(
            value: _CurrentTrackPlayer(tracks[9]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MobileLibraryView(
              library: library,
              section: LibrarySection.songs,
              search: search,
              onScan: () {},
              onCancelScan: () {},
              onAddFolder: () {},
              onCreatePlaylist: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(find.text('歌曲30'), findsOneWidget);
    expect(find.text('歌曲10'), findsNothing);

    await tester.tap(find.byTooltip('定位当前播放'));
    await tester.pumpAndSettle();
    expect(find.text('歌曲10'), findsOneWidget);
  });
}
