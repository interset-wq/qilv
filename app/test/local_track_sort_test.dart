import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/local_track_sort.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/library/library_mobile.dart';
import 'package:qilv/features/library/local_sort_button.dart';
import 'package:qilv/features/library/track_row.dart';
import 'package:qilv/features/shell/shell_navigation.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SortApi extends ApiClient {
  _SortApi() : super(baseUrl: 'http://127.0.0.1:1', token: 't');

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => const [];

  @override
  Future<List<LocalTrack>> favorites() async => const [];

  @override
  Future<List<LibraryRoot>> roots() async => const [];

  @override
  Future<List<PlaylistInfo>> playlists() async => const [];

  @override
  Future<List<PlayHistoryEntry>> playHistory({int limit = 50}) async =>
      const [];

  @override
  Future<int> scan(String path) async => 0;
}

class _FakePlayerController extends ChangeNotifier implements PlayerController {
  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTrack _track(
  String title, {
  String artist = 'Artist',
  String album = 'Album',
  int duration = 100,
  int size = 1000,
}) => LocalTrack(
  path: '/music/$title.mp3',
  title: title,
  artist: artist,
  album: album,
  format: 'mp3',
  size: size,
  duration: duration,
  favorite: false,
);

void main() {
  test('local track sort orders handle metadata and numeric fields', () {
    final tracks = [
      _track('beta', artist: 'B', album: 'Z', duration: 90, size: 500),
      _track('Alpha', artist: 'a', album: 'A', duration: 300, size: 900),
      _track('Gamma', artist: 'A', album: 'A', duration: 120, size: 700),
    ];
    expect(
      sortLocalTracks(
        tracks,
        LocalTrackSort.defaultOrder,
      ).map((track) => track.title),
      ['beta', 'Alpha', 'Gamma'],
    );
    expect(
      sortLocalTracks(tracks, LocalTrackSort.title).map((track) => track.title),
      ['Alpha', 'beta', 'Gamma'],
    );
    expect(
      sortLocalTracks(
        tracks,
        LocalTrackSort.artist,
      ).map((track) => track.title),
      ['Alpha', 'Gamma', 'beta'],
    );
    expect(
      sortLocalTracks(tracks, LocalTrackSort.album).map((track) => track.title),
      ['Alpha', 'Gamma', 'beta'],
    );
    expect(
      sortLocalTracks(
        tracks,
        LocalTrackSort.durationDesc,
      ).map((track) => track.title),
      ['Alpha', 'Gamma', 'beta'],
    );
    expect(
      sortLocalTracks(
        tracks,
        LocalTrackSort.sizeDesc,
      ).map((track) => track.title),
      ['Alpha', 'Gamma', 'beta'],
    );
  });

  test('library controller loads and persists local sort order', () async {
    SharedPreferences.setMockInitialValues({
      'library.autoScan.completed.v1': true,
      librarySortOrderKey: 'title',
    });
    final controller = LibraryController(_SortApi());
    await controller.load();
    expect(controller.sortOrder, LocalTrackSort.title);
    await controller.setSortOrder(LocalTrackSort.sizeDesc);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(librarySortOrderKey), 'sizeDesc');

    final reloaded = LibraryController(_SortApi());
    await reloaded.load();
    expect(reloaded.sortOrder, LocalTrackSort.sizeDesc);
  });

  testWidgets('sort button menu updates library sort order', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final library = LibraryController(_SortApi());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: LocalTrackSortButton(library: library)),
      ),
    );
    expect(find.byTooltip('排序方式：默认排序'), findsOneWidget);
    await tester.tap(find.byType(LocalTrackSortButton));
    await tester.pumpAndSettle();
    expect(find.text('按标题'), findsOneWidget);
    expect(find.text('按时长（长到短）'), findsOneWidget);
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<LocalTrackSort>, '按标题'),
    );
    await tester.pumpAndSettle();
    expect(library.sortOrder, LocalTrackSort.title);
    expect(find.byTooltip('排序方式：按标题'), findsOneWidget);
  });

  testWidgets('mobile library displays tracks in chosen sort order', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final api = _SortApi();
    final library = LibraryController(api)
      ..tracks = [_track('Zeta'), _track('Alpha'), _track('Mid')]
      ..sortOrder = LocalTrackSort.title;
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
    final titles = tester
        .widgetList<TrackRow>(find.byType(TrackRow))
        .map((row) => row.track.title)
        .toList();
    expect(titles, ['Alpha', 'Mid', 'Zeta']);
    expect(find.byTooltip('排序方式：按标题'), findsOneWidget);
  });
}
