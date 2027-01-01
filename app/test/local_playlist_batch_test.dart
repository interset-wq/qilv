import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/features/library/local_tracks_batch_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _FakePlaylistApi extends ApiClient {
  _FakePlaylistApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final calls = <String>[];
  List<PlaylistInfo> items = const [
    PlaylistInfo(id: 3, name: '夜行歌单', trackCount: 2),
    PlaylistInfo(id: 4, name: '清晨歌单', trackCount: 0),
  ];

  @override
  Future<List<PlaylistInfo>> playlists() async => items;

  @override
  Future<void> addToPlaylist(int playlistId, List<String> paths) async {
    calls.add('add:$playlistId:${paths.join(',')}');
  }

  @override
  Future<int> removeFromPlaylist(int playlistId, List<String> paths) async {
    calls.add('remove:$playlistId:${paths.join(',')}');
    return paths.length;
  }

  List<LocalTrack> favoriteTracks = const [];

  @override
  Future<int> setFavorites(List<String> paths, {required bool favorite}) async {
    calls.add('favorites:${favorite ? 1 : 0}:${paths.join(',')}');
    return paths.length;
  }

  @override
  Future<List<LocalTrack>> favorites() async => favoriteTracks;

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => favoriteTracks;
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

const _playlist = PlaylistInfo(id: 3, name: '夜行歌单', trackCount: 2);

Widget _app({
  required _FakePlaylistApi api,
  required LibraryController library,
  required MusicPlaylist viewPlaylist,
  required void Function(bool?) onResult,
}) {
  return MultiProvider(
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
              onPressed: () async {
                final result = await openLocalTracksBatchPage(
                  context,
                  playlist: viewPlaylist,
                  tracks: _tracks,
                );
                onResult(result);
              },
              child: const Text('打开批量操作'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('local batch page only removes checked tracks', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _FakePlaylistApi();
    final library = LibraryController(api)..playlists = api.items;
    bool? result;
    await tester.pumpWidget(
      _app(
        api: api,
        library: library,
        viewPlaylist: MusicPlaylist.local(
          _playlist,
          tracks: _tracks,
          loaded: true,
        ),
        onResult: (value) => result = value,
      ),
    );

    await tester.tap(find.text('打开批量操作'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalTracksBatchPage), findsOneWidget);
    expect(find.text('全选'), findsOneWidget);
    expect(find.text('已选择 0 / 2 首'), findsOneWidget);
    expect(find.text('请先勾选要操作的曲目'), findsOneWidget);
    expect(find.text('入队'), findsOneWidget);
    expect(find.text('加歌单'), findsOneWidget);
    expect(find.text('移出'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '移出'))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    expect(find.text('已选择 1 / 2 首'), findsOneWidget);
    final selectAll = tester.widget<Checkbox>(find.byType(Checkbox).first);
    expect(selectAll.tristate, isTrue);
    expect(selectAll.value, isNull);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '移出'))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.widgetWithText(FilledButton, '移出'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('remove:3:/music/a.flac'));
    expect(result, isTrue);
    expect(find.text('打开批量操作'), findsOneWidget);
  });

  testWidgets('local batch page adds selected tracks to another playlist', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _FakePlaylistApi();
    final library = LibraryController(api)..playlists = api.items;
    await tester.pumpWidget(
      _app(
        api: api,
        library: library,
        viewPlaylist: MusicPlaylist.local(
          _playlist,
          tracks: _tracks,
          loaded: true,
        ),
        onResult: (_) {},
      ),
    );

    await tester.tap(find.text('打开批量操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '加歌单'));
    await tester.pumpAndSettle();
    expect(find.text('添加 1 首曲目到歌单'), findsOneWidget);
    expect(find.text('清晨歌单'), findsOneWidget);
    expect(find.text('夜行歌单'), findsNothing);

    await tester.tap(find.text('清晨歌单'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('add:4:/music/b.mp3'));
    expect(find.byType(LocalTracksBatchPage), findsOneWidget);
  });

  testWidgets('favorites batch page unfavorites checked tracks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _FakePlaylistApi();
    final library = LibraryController(api)
      ..playlists = api.items
      ..favorites = _tracks;
    bool? result;
    await tester.pumpWidget(
      _app(
        api: api,
        library: library,
        viewPlaylist: MusicPlaylist.favorites(_tracks),
        onResult: (value) => result = value,
      ),
    );

    await tester.tap(find.text('打开批量操作'));
    await tester.pumpAndSettle();
    expect(find.text('取消收藏'), findsOneWidget);
    expect(find.text('移出'), findsNothing);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '取消收藏'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('favorites:0:/music/a.flac'));
    expect(result, isTrue);
    expect(find.text('打开批量操作'), findsOneWidget);
  });
}
