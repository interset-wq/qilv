import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/library/local_tracks_batch_page.dart';
import 'package:qilv/features/library/local_playlist_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _FakePlaylistApi extends ApiClient {
  _FakePlaylistApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final calls = <String>[];
  List<PlaylistInfo> items = const [
    PlaylistInfo(id: 3, name: '夜行歌单', trackCount: 0),
  ];
  List<LocalTrack> playlistTracksData = const [];

  @override
  Future<List<LocalTrack>> playlistTracks(int playlistId) async =>
      playlistTracksData;

  @override
  Future<List<PlaylistInfo>> playlists() async => items;

  @override
  Future<PlaylistInfo> renamePlaylist(int playlistId, String name) async {
    calls.add('rename:$playlistId:$name');
    final playlist = PlaylistInfo(id: playlistId, name: name, trackCount: 0);
    items = [playlist];
    return playlist;
  }

  @override
  Future<void> deletePlaylist(int playlistId) async {
    calls.add('delete:$playlistId');
    items = const [];
  }

  @override
  Future<int> removeFromPlaylist(int playlistId, List<String> paths) async {
    calls.add('remove:$playlistId:${paths.join(',')}');
    final before = playlistTracksData.length;
    playlistTracksData = [
      for (final track in playlistTracksData)
        if (!paths.contains(track.path)) track,
    ];
    items = [
      for (final playlist in items)
        if (playlist.id == playlistId)
          PlaylistInfo(
            id: playlist.id,
            name: playlist.name,
            trackCount: playlistTracksData.length,
          )
        else
          playlist,
    ];
    return before - playlistTracksData.length;
  }

  @override
  Future<void> reorderPlaylist(int playlistId, List<String> paths) async {
    calls.add('reorder:$playlistId:${paths.join(',')}');
    final byPath = {for (final track in playlistTracksData) track.path: track};
    playlistTracksData = [
      for (final path in paths)
        if (byPath[path] != null) byPath[path]!,
    ];
  }
}

class _FakePlayerController extends ChangeNotifier implements PlayerController {
  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _tracks = [
  LocalTrack(
    path: '/music/a.flac',
    title: '第一首',
    artist: '歌手甲',
    album: '专辑甲',
    format: 'flac',
    size: 1024,
    duration: 200,
    favorite: false,
  ),
  LocalTrack(
    path: '/music/b.mp3',
    title: '第二首',
    artist: '歌手乙',
    album: '专辑乙',
    format: 'mp3',
    size: 1024,
    duration: 180,
    favorite: false,
  ),
];

void main() {
  testWidgets('local playlist opens as a full-screen Stack page and deletes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _FakePlaylistApi();
    final library = LibraryController(api)..playlists = api.items;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () =>
                      openLocalPlaylistPage(context, library.playlists.first),
                  child: const Text('打开本地歌单'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开本地歌单'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalPlaylistPage), findsOneWidget);
    expect(find.byType(Stack), findsWidgets);
    expect(find.text('本地歌单'), findsOneWidget);
    expect(find.text('夜行歌单'), findsOneWidget);
    expect(find.text('播放全部'), findsOneWidget);
    expect(find.byTooltip('随机'), findsOneWidget);
    expect(find.text('随机'), findsNothing);
    expect(find.byTooltip('批量操作'), findsOneWidget);
    expect(find.text('批量操作'), findsNothing);
    expect(find.text('这个歌单还是空的'), findsOneWidget);

    await tester.tap(find.byTooltip('歌单操作'));
    await tester.pumpAndSettle();
    expect(find.text('重命名歌单'), findsOneWidget);
    await tester.tap(find.text('删除歌单'));
    await tester.pumpAndSettle();
    expect(find.text('删除歌单？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('delete:3'));
    expect(find.byType(LocalPlaylistPage), findsNothing);
    expect(find.text('打开本地歌单'), findsOneWidget);
  });

  testWidgets('local playlist batch removal reloads the track list', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _FakePlaylistApi()
      ..items = const [PlaylistInfo(id: 3, name: '夜行歌单', trackCount: 2)]
      ..playlistTracksData = _tracks;
    final library = LibraryController(api)..playlists = api.items;
    final player = _FakePlayerController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(value: player),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () =>
                      openLocalPlaylistPage(context, library.playlists.first),
                  child: const Text('打开本地歌单'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开本地歌单'));
    await tester.pumpAndSettle();
    expect(find.text('第一首'), findsOneWidget);
    expect(find.text('第二首'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('搜索歌单曲目'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '歌手乙');
    await tester.pump();
    expect(find.text('第一首'), findsNothing);
    expect(find.text('第二首'), findsOneWidget);
    expect(find.text('播放全部（2）'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(find.text('第一首'), findsOneWidget);
    await tester.tap(find.byTooltip('退出搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('搜索歌单曲目'), findsOneWidget);

    await tester.tap(find.byTooltip('批量操作'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalTracksBatchPage), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '移出'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('remove:3:/music/a.flac'));
    expect(find.byType(LocalTracksBatchPage), findsNothing);
    expect(find.text('第一首'), findsNothing);
    expect(find.text('第二首'), findsOneWidget);
  });

  testWidgets('local playlist reorders tracks with drag handles', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _FakePlaylistApi()
      ..items = const [PlaylistInfo(id: 3, name: '夜行歌单', trackCount: 2)]
      ..playlistTracksData = _tracks;
    final library = LibraryController(api)..playlists = api.items;
    final player = _FakePlayerController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(value: player),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () =>
                      openLocalPlaylistPage(context, library.playlists.first),
                  child: const Text('打开本地歌单'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开本地歌单'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(2));
    final list = tester.widget<SliverReorderableList>(
      find.byType(SliverReorderableList),
    );
    expect(list.onReorderItem, isNotNull);
    list.onReorderItem!(0, 1);
    await tester.pumpAndSettle();
    expect(api.calls, contains('reorder:3:/music/b.mp3,/music/a.flac'));
  });
}
