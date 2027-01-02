import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/core/track_metadata_batch.dart';
import 'package:qilv/features/library/local_tracks_batch_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _MetadataBatchApi extends ApiClient {
  _MetadataBatchApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final calls =
      <({List<String> paths, String? title, String? artist, String? album})>[];
  List<LocalTrack> libraryTracks = const [];
  TrackMetadataBatchSummary Function(List<String> paths)? summaryBuilder;

  @override
  Future<TrackMetadataBatchSummary> updateLibraryTrackMetadataBatch(
    List<String> paths, {
    String? title,
    String? artist,
    String? album,
  }) async {
    calls.add((
      paths: List.of(paths),
      title: title,
      artist: artist,
      album: album,
    ));
    final custom = summaryBuilder;
    if (custom != null) return custom(paths);
    return TrackMetadataBatchSummary(
      updated: paths.length,
      failed: 0,
      results: [
        for (final path in paths)
          TrackMetadataBatchItemResult(
            path: path,
            status: 'updated',
            track: _track(path, artist: artist ?? '歌手'),
          ),
      ],
    );
  }

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => libraryTracks;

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
  final updated = <LocalTrack>[];

  @override
  Future<void> updateTrackMetadata(LocalTrack track) async {
    updated.add(track);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTrack _track(String path, {String artist = '歌手', String album = '专辑'}) =>
    LocalTrack(
      path: path,
      title: path.split('/').last,
      artist: artist,
      album: album,
      format: path.split('.').last,
      size: 1024,
      duration: 180,
      favorite: false,
    );

const _remoteTrack = LocalTrack(
  path: '',
  title: '在线曲目',
  artist: '歌手',
  album: '',
  format: 'mp3',
  size: 0,
  duration: 180,
  favorite: false,
  remoteSource: 'mock',
  remoteId: 'r1',
  remotePayload: {'id': 'r1'},
);

Widget _batchApp(
  _MetadataBatchApi api,
  List<LocalTrack> tracks,
  _FakePlayerController player,
) {
  final library = LibraryController(api);
  return MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<LibraryController>.value(value: library),
      ChangeNotifierProvider<PlayerController>.value(value: player),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: LocalTracksBatchPage(
        playlist: MusicPlaylist.allTracks(tracks),
        tracks: tracks,
      ),
    ),
  );
}

void main() {
  testWidgets('batch metadata edits selected fields for local and SAF tracks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _MetadataBatchApi();
    const contentPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsong.mp3';
    final first = _track('/music/a.mp3');
    final second = _track(contentPath);
    api.libraryTracks = [
      _track('/music/a.mp3', artist: '新歌手'),
      _track(contentPath, artist: '新歌手'),
    ];
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [first, second], player));
    await tester.pump();
    expect(find.text('编辑信息'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).at(1));
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '编辑信息'));
    await tester.pumpAndSettle();
    expect(find.text('批量编辑歌曲信息'), findsOneWidget);
    expect(find.textContaining('不会修改音频文件、音频标签或封面'), findsOneWidget);

    final updateButton = find.widgetWithText(FilledButton, '更新信息');
    expect(tester.widget<FilledButton>(updateButton).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('batch-metadata-artist')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), '新歌手');
    await tester.pump();
    expect(tester.widget<FilledButton>(updateButton).onPressed, isNotNull);
    await tester.tap(updateButton);
    await tester.pumpAndSettle();

    expect(api.calls, hasLength(1));
    expect(api.calls.single.paths, ['/music/a.mp3', contentPath]);
    expect(api.calls.single.title, isNull);
    expect(api.calls.single.artist, '新歌手');
    expect(api.calls.single.album, isNull);
    expect(player.updated.map((track) => track.path), [
      '/music/a.mp3',
      contentPath,
    ]);
    expect(find.text('已更新 2 首曲目的信息'), findsOneWidget);
  });

  testWidgets('batch metadata requires a valid title when title is selected', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _MetadataBatchApi();
    final player = _FakePlayerController();
    await tester.pumpWidget(
      _batchApp(api, [_track('/music/a.mp3'), _track('/music/b.mp3')], player),
    );
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '编辑信息'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('batch-metadata-title')));
    await tester.pump();
    expect(find.text('曲目名称不能为空'), findsOneWidget);
    expect(find.textContaining('为多首曲目设置相同歌名'), findsOneWidget);
    final updateButton = find.widgetWithText(FilledButton, '更新信息');
    expect(tester.widget<FilledButton>(updateButton).onPressed, isNull);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
  });

  testWidgets('batch metadata reports mapped per-track failures', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _MetadataBatchApi()
      ..summaryBuilder = (paths) => TrackMetadataBatchSummary(
        updated: 0,
        failed: 1,
        results: [
          TrackMetadataBatchItemResult(
            path: paths.single,
            status: 'failed',
            code: 'metadata_invalid',
            message: 'Track title is required',
          ),
        ],
      );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [_track('/music/a.mp3')], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '编辑信息'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('batch-metadata-album')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(2), '新专辑');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '更新信息'));
    await tester.pumpAndSettle();

    expect(find.text('更新歌曲信息失败'), findsOneWidget);
    expect(find.textContaining('歌曲信息不完整，请检查标题。'), findsOneWidget);
    expect(find.textContaining('Track title is required'), findsNothing);
    expect(player.updated, isEmpty);
  });

  testWidgets('batch metadata action ignores remote-only selections', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _MetadataBatchApi();
    final library = LibraryController(api);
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
          home: const Scaffold(body: _RemoteBatchHost()),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('打开远程批量'));
    await tester.pumpAndSettle();
    expect(find.text('编辑信息'), findsNothing);
  });
}

class _RemoteBatchHost extends StatelessWidget {
  const _RemoteBatchHost();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => LocalTracksBatchPage(
                playlist: MusicPlaylist.allTracks(const [_remoteTrack]),
                tracks: const [_remoteTrack],
              ),
            ),
          );
        },
        child: const Text('打开远程批量'),
      ),
    );
  }
}
