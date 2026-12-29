import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/library/local_playlist_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _FakePlaylistApi extends ApiClient {
  _FakePlaylistApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final calls = <String>[];
  List<PlaylistInfo> items = const [
    PlaylistInfo(id: 3, name: '夜行歌单', trackCount: 0),
  ];

  @override
  Future<List<LocalTrack>> playlistTracks(int playlistId) async => const [];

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
}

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
    expect(find.text('随机'), findsOneWidget);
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
}
