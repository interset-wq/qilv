import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/toolbox/duplicates_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _DuplicateApi extends ApiClient {
  _DuplicateApi(this.groups) : super(baseUrl: 'http://127.0.0.1:1', token: 't');

  List<List<LocalTrack>> groups;
  final deleteCalls = <List<String>>[];

  @override
  Future<List<List<LocalTrack>>> duplicates() async => groups;

  @override
  Future<int> deleteTracksFromLibrary(List<String> paths) async {
    deleteCalls.add(List.of(paths));
    final removed = paths.toSet();
    final next = <List<LocalTrack>>[];
    for (final group in groups) {
      final kept = [
        for (final track in group)
          if (!removed.contains(track.path)) track,
      ];
      if (kept.length > 1) next.add(kept);
    }
    groups = next;
    return removed.length;
  }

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
}

class _FakePlayerController extends ChangeNotifier implements PlayerController {
  LocalTrack? playedTrack;
  List<LocalTrack> playedQueue = const [];

  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  Future<void> playTrack(LocalTrack track, {List<LocalTrack>? from}) async {
    playedTrack = track;
    playedQueue = List.of(from ?? [track]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _first = LocalTrack(
  path: '/music/a/song.mp3',
  title: 'Long Song',
  artist: 'Artist',
  album: 'Album',
  format: 'mp3',
  size: 5 * 1024 * 1024,
  duration: 240,
  favorite: false,
);
const _second = LocalTrack(
  path: '/music/b/song.flac',
  title: 'Long Song',
  artist: 'Artist',
  album: 'Album',
  format: 'flac',
  size: 5 * 1024 * 1024,
  duration: 240,
  favorite: false,
);

Widget _app(
  _DuplicateApi api,
  LibraryController library,
  _FakePlayerController player,
) {
  return MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<LibraryController>.value(value: library),
      ChangeNotifierProvider<PlayerController>.value(value: player),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: const DuplicatesPage()),
  );
}

void main() {
  testWidgets('duplicates show reasons, preview, and keep with confirmation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _DuplicateApi([
      [_first, _second],
    ]);
    final library = LibraryController(api);
    final player = _FakePlayerController();
    await tester.pumpWidget(_app(api, library, player));
    await tester.pumpAndSettle();

    expect(find.text('共同点：标题、歌手与文件大小相同（5.0 MB）'), findsOneWidget);
    expect(find.text('MP3 · 4:00 · 175 kbps · 5.0 MB'), findsOneWidget);
    expect(find.text('FLAC · 4:00 · 175 kbps · 5.0 MB'), findsOneWidget);

    await tester.tap(find.byTooltip('试听此文件').first);
    await tester.pumpAndSettle();
    expect(player.playedTrack?.path, _first.path);
    expect(player.playedQueue.map((item) => item.path), [
      _first.path,
      _second.path,
    ]);

    await tester.tap(find.byTooltip('保留此文件并清理其他记录').first);
    await tester.pumpAndSettle();
    expect(find.text('保留这个文件并清理其他记录？'), findsOneWidget);
    expect(find.textContaining('移除以下 1 条重复记录'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(api.deleteCalls, isEmpty);

    await tester.tap(find.byTooltip('保留此文件并清理其他记录').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保留并移除其余记录'));
    await tester.pumpAndSettle();
    expect(api.deleteCalls, [
      [_second.path],
    ]);
    expect(find.text('已保留“Long Song”，移除 1 条曲库记录'), findsOneWidget);
    expect(find.text('暂未发现明显的重复候选'), findsOneWidget);
  });

  testWidgets('duplicates keep action reports failed cleanup', (tester) async {
    final api = _FailingDuplicateApi();
    final library = LibraryController(api);
    final player = _FakePlayerController();
    await tester.pumpWidget(_app(api, library, player));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保留此文件并清理其他记录').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保留并移除其余记录'));
    await tester.pumpAndSettle();
    expect(find.textContaining('清理重复记录失败'), findsOneWidget);
  });
}

class _FailingDuplicateApi extends _DuplicateApi {
  _FailingDuplicateApi()
    : super(const [
        [_first, _second],
      ]);

  @override
  Future<int> deleteTracksFromLibrary(List<String> paths) async {
    throw const ApiException('storage failed', code: 'storage_error');
  }
}
