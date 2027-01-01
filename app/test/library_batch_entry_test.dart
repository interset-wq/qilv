import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/library/library_mobile.dart';
import 'package:qilv/features/library/local_tracks_batch_page.dart';
import 'package:qilv/features/shell/shell_navigation.dart';
import 'package:qilv/theme/app_theme.dart';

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
  testWidgets('mobile library list opens shared batch page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    final library = LibraryController(api)..tracks = _tracks;
    final player = _FakePlayerController();
    final search = TextEditingController();
    addTearDown(search.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(value: player),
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
    await tester.pump();

    expect(find.text('第一首'), findsOneWidget);
    expect(find.byTooltip('批量操作'), findsOneWidget);
    await tester.tap(find.byTooltip('批量操作'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalTracksBatchPage), findsOneWidget);
    expect(find.text('入队'), findsOneWidget);
    expect(find.text('加歌单'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('移出'), findsNothing);
  });
}
