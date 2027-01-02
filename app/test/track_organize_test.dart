import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/core/track_organize.dart';
import 'package:qilv/features/library/local_tracks_batch_page.dart';
import 'package:qilv/features/library/track_organize_actions.dart';
import 'package:qilv/features/library/track_row.dart';
import 'package:qilv/theme/app_theme.dart';

class _OrganizeApi extends ApiClient {
  _OrganizeApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final calls =
      <
        ({
          List<String> paths,
          String template,
          List<ContentOrganizeMove> contentMoves,
        })
      >[];
  final planCalls = <({List<String> paths, String template})>[];
  final undoCalls = <int>[];
  final undoPlanCalls = <int>[];
  List<LocalTrack> libraryTracks = const [];
  TrackOrganizeSummary Function(List<String> paths)? summaryBuilder;
  TrackOrganizeSummary Function(
    List<String> paths,
    List<ContentOrganizeMove> contentMoves,
  )?
  contentSummaryBuilder;
  List<ContentOrganizePlanItem> Function(List<String> paths)? planBuilder;
  TrackOrganizeUndoSummary Function()? undoBuilder;
  TrackOrganizeUndoPlan Function(int batchId)? undoPlanBuilder;
  void Function()? onUndo;
  List<ContentOrganizeRestore> lastRestores = const [];
  List<ContentOrganizeFailure> lastFailures = const [];

  @override
  Future<List<ContentOrganizePlanItem>> planContentOrganize(
    List<String> paths, {
    required String template,
  }) async {
    planCalls.add((paths: List.of(paths), template: template));
    final custom = planBuilder;
    if (custom != null) return custom(paths);
    return const [];
  }

  @override
  Future<TrackOrganizeSummary> organizeLibraryTracks(
    List<String> paths, {
    required String template,
    List<ContentOrganizeMove> contentMoves = const [],
  }) async {
    calls.add((
      paths: List.of(paths),
      template: template,
      contentMoves: List.of(contentMoves),
    ));
    final contentCustom = contentSummaryBuilder;
    if (contentCustom != null) return contentCustom(paths, contentMoves);
    final custom = summaryBuilder;
    if (custom != null) return custom(paths);
    return TrackOrganizeSummary(
      renamed: paths.length + contentMoves.length,
      unchanged: 0,
      skipped: 0,
      failed: 0,
      results: [
        for (final path in paths)
          TrackOrganizeItemResult(
            path: path,
            newPath: '/music/new/${path.split('/').last}',
            status: 'renamed',
          ),
        for (final move in contentMoves)
          TrackOrganizeItemResult(
            path: move.oldPath,
            newPath: move.newPath,
            status: 'renamed',
          ),
      ],
    );
  }

  @override
  Future<TrackOrganizeUndoPlan> planUndoOrganizeLibraryTracks({
    int batchId = 0,
  }) async {
    undoPlanCalls.add(batchId);
    final custom = undoPlanBuilder;
    if (custom != null) return custom(batchId);
    return TrackOrganizeUndoPlan(batchId: batchId);
  }

  @override
  Future<TrackOrganizeUndoSummary> undoOrganizeLibraryTracks({
    int batchId = 0,
    List<ContentOrganizeRestore> contentRestores = const [],
    List<ContentOrganizeFailure> contentFailures = const [],
  }) async {
    undoCalls.add(batchId);
    lastRestores = List.of(contentRestores);
    lastFailures = List.of(contentFailures);
    onUndo?.call();
    final custom = undoBuilder;
    if (custom != null) return custom();
    return TrackOrganizeUndoSummary(
      batchId: batchId,
      restored: 1,
      failed: 0,
      results: const [],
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
  Map<String, String>? appliedRenames;
  List<LocalTrack> refreshedTracks = const [];

  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  Future<void> applyTrackPathRenames(
    Map<String, String> renames, {
    Iterable<LocalTrack> refreshedTracks = const [],
  }) async {
    appliedRenames = Map.of(renames);
    this.refreshedTracks = List.of(refreshedTracks);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTrack _track(String path, {String? title, String? artist, String? album}) {
  return LocalTrack(
    path: path,
    title: title ?? path.split('/').last,
    artist: artist ?? '歌手',
    album: album ?? '专辑',
    format: path.split('.').last,
    size: 1024,
    duration: 180,
    favorite: false,
  );
}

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
  _OrganizeApi api,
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
  setUp(resetOrganizeTemplateForTest);

  test('local organize accepts filesystem and Android SAF document paths', () {
    expect(supportsLocalFileOrganize(_track('/music/a.mp3')), isTrue);
    expect(supportsLocalFileOrganize(_track(r'C:\Music\a.flac')), isTrue);
    expect(
      supportsLocalFileOrganize(
        _track(
          'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsong.mp3',
        ),
      ),
      isTrue,
    );
    expect(
      supportsLocalFileOrganize(
        _track('content://media/external/audio/media/1'),
      ),
      isFalse,
    );
    expect(supportsLocalFileOrganize(_track('relative/a.mp3')), isFalse);
    expect(supportsLocalFileOrganize(_remoteTrack), isFalse);
  });

  test('organize preview mirrors sanitizing and empty segment rules', () {
    expect(
      renderOrganizePathPreview(
        template: '{artist}/{album}/{title}',
        title: 'Night / Song?',
        artist: 'AC/DC',
        album: '',
        extension: 'flac',
      ),
      'AC_DC/Night _ Song.flac',
    );
    expect(
      renderOrganizePathPreview(
        template: '{artist} - {title}',
        title: 'Title',
        artist: '',
        album: '',
        extension: '.mp3',
      ),
      'Title.mp3',
    );
    expect(
      renderOrganizePathPreview(
        template: '{title}',
        title: 'CON',
        extension: 'mp3',
      ),
      '_CON.mp3',
    );
  });

  testWidgets('batch page renames supported tracks and updates live queue', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _OrganizeApi();
    final old = _track(
      '/music/old.mp3',
      title: 'Old Title',
      artist: '歌手',
      album: '专辑',
    );
    final newTrack = LocalTrack(
      path: '/music/歌手/专辑/Old Title.mp3',
      title: 'Old Title',
      artist: '歌手',
      album: '专辑',
      format: 'mp3',
      size: 1024,
      duration: 180,
      favorite: false,
      cover: '/api/v1/tracks/cover?path=new&v=2',
    );
    api.libraryTracks = [newTrack];
    api.summaryBuilder = (paths) => TrackOrganizeSummary(
      renamed: 1,
      unchanged: 0,
      skipped: 0,
      failed: 0,
      results: [
        TrackOrganizeItemResult(
          path: paths.single,
          newPath: newTrack.path,
          status: 'renamed',
        ),
      ],
    );
    final content = _track(
      'content://media/external/audio/media/2',
      title: 'Android',
    );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [old, content], player));
    await tester.pump();
    expect(find.text('整理文件'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).at(1));
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    expect(find.text('整理与重命名文件'), findsOneWidget);
    expect(
      find.textContaining('另有 1 首因不是可整理的本地文件或 Android SAF 文件夹曲目将被跳过'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '{artist}/{album}/{title}');
    await tester.pump();
    expect(find.text('示例：歌手/专辑/Old Title.mp3'), findsOneWidget);
    expect(find.textContaining('模板包含 /'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();

    expect(api.calls, hasLength(1));
    expect(api.calls.single.paths, ['/music/old.mp3']);
    expect(api.calls.single.template, '{artist}/{album}/{title}');
    expect(player.appliedRenames, {
      '/music/old.mp3': '/music/歌手/专辑/Old Title.mp3',
    });
    expect(player.refreshedTracks.single.path, newTrack.path);
    expect(player.refreshedTracks.single.cover, newTrack.cover);
    expect(find.text('已重命名 1 首曲目，跳过 1 首'), findsOneWidget);
  });

  testWidgets('cancelling organize makes no API call', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _OrganizeApi();
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [_track('/music/a.mp3')], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('organize reports mapped per-track failures', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _OrganizeApi()
      ..summaryBuilder = (paths) => TrackOrganizeSummary(
        renamed: 0,
        unchanged: 0,
        skipped: 0,
        failed: 1,
        results: [
          TrackOrganizeItemResult(
            path: paths.single,
            status: 'failed',
            code: 'target_exists',
            message: 'Target file already exists',
          ),
        ],
      );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [_track('/music/a.mp3')], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();

    expect(find.text('整理文件失败'), findsOneWidget);
    expect(find.textContaining('a.mp3：目标文件已存在，未覆盖。'), findsOneWidget);
    expect(find.textContaining('Target file already exists'), findsNothing);
    expect(player.appliedRenames, isNull);
    await tester.tap(find.widgetWithText(TextButton, '知道了'));
    await tester.pumpAndSettle();
    expect(find.text('整理文件失败'), findsNothing);
  });

  testWidgets('successful organize can undo and updates live queue', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _OrganizeApi();
    final old = _track(
      '/music/old.mp3',
      title: 'Old Title',
      artist: '歌手',
      album: '专辑',
    );
    final newTrack = old.withPath('/music/歌手 - Old Title.mp3');
    api.libraryTracks = [newTrack];
    api.summaryBuilder = (paths) => TrackOrganizeSummary(
      renamed: 1,
      unchanged: 0,
      skipped: 0,
      failed: 0,
      batchId: 42,
      results: [
        TrackOrganizeItemResult(
          path: paths.single,
          newPath: newTrack.path,
          status: 'renamed',
        ),
      ],
    );
    api.onUndo = () => api.libraryTracks = [old];
    api.undoBuilder = () => TrackOrganizeUndoSummary(
      batchId: 42,
      restored: 1,
      failed: 0,
      results: [
        TrackOrganizeUndoItemResult(
          path: newTrack.path,
          restoredPath: old.path,
          status: 'restored',
        ),
      ],
    );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [old], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();

    expect(find.text('整理完成'), findsOneWidget);
    expect(find.textContaining('已重命名 1 首曲目'), findsOneWidget);
    expect(player.appliedRenames, {old.path: newTrack.path});

    await tester.tap(find.widgetWithText(FilledButton, '撤销本次整理'));
    await tester.pumpAndSettle();
    expect(find.text('撤销本次整理？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '撤销整理'));
    await tester.pumpAndSettle();

    expect(api.undoCalls, [42]);
    expect(player.appliedRenames, {newTrack.path: old.path});
    expect(player.refreshedTracks.single.path, old.path);
    expect(find.text('已恢复 1 首曲目到原路径'), findsOneWidget);
  });

  testWidgets('undo reports mapped per-track restore failures', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _OrganizeApi();
    final old = _track('/music/old.mp3', title: 'Old Title');
    final newTrack = old.withPath('/music/新目录/Old Title.mp3');
    api.libraryTracks = [newTrack];
    api.summaryBuilder = (_) => TrackOrganizeSummary(
      renamed: 1,
      unchanged: 0,
      skipped: 0,
      failed: 0,
      batchId: 7,
      results: [
        TrackOrganizeItemResult(
          path: old.path,
          newPath: newTrack.path,
          status: 'renamed',
        ),
      ],
    );
    api.undoBuilder = () => TrackOrganizeUndoSummary(
      batchId: 7,
      restored: 1,
      failed: 1,
      results: [
        TrackOrganizeUndoItemResult(
          path: '/music/b.mp3',
          restoredPath: '/music/a.mp3',
          status: 'restored',
        ),
        TrackOrganizeUndoItemResult(
          path: newTrack.path,
          restoredPath: old.path,
          status: 'failed',
          code: 'target_exists',
          message: 'Original path is already occupied',
        ),
      ],
    );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [old], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '撤销本次整理'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '撤销整理'));
    await tester.pumpAndSettle();

    expect(find.text('部分曲目未能恢复'), findsOneWidget);
    expect(find.textContaining('old.mp3：目标文件已存在，未覆盖。'), findsOneWidget);
    expect(
      find.textContaining('Original path is already occupied'),
      findsNothing,
    );
    await tester.tap(find.widgetWithText(TextButton, '知道了'));
    await tester.pumpAndSettle();
    expect(find.text('部分曲目未能恢复'), findsNothing);
  });

  test('organize summary parses batch id and undo response', () {
    final summary = TrackOrganizeSummary.fromJson({
      'renamed': 2,
      'unchanged': 0,
      'skipped': 0,
      'failed': 0,
      'batchId': 9,
      'results': <Object>[],
    });
    expect(summary.batchId, 9);
    expect(summary.canUndo, isTrue);
    final undo = TrackOrganizeUndoSummary.fromJson({
      'batchId': 9,
      'restored': 1,
      'failed': 1,
      'results': [
        {
          'path': '/music/new.mp3',
          'restoredPath': '/music/old.mp3',
          'status': 'restored',
        },
      ],
    });
    expect(undo.restoredRenames, {'/music/new.mp3': '/music/old.mp3'});
  });

  testWidgets('batch page hides organize action without local files', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _OrganizeApi();
    final player = _FakePlayerController();
    await tester.pumpWidget(
      _batchApp(api, [
        _track('content://media/external/audio/media/1'),
        _remoteTrack,
      ], player),
    );
    await tester.pump();
    expect(find.text('整理文件'), findsNothing);
  });

  testWidgets('track row exposes organize for local files', (tester) async {
    final api = _OrganizeApi();
    final track = _track('/music/a.mp3');
    api.libraryTracks = [track.withPath('/music/歌手 - a.mp3')];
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
          home: Scaffold(
            body: TrackRow(track: track, queue: [track]),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('整理文件'), findsOneWidget);
    await tester.tap(find.text('整理文件'));
    await tester.pumpAndSettle();
    expect(find.text('整理与重命名文件'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();
    expect(api.calls, hasLength(1));
    expect(api.calls.single.paths, ['/music/a.mp3']);
    expect(find.text('已重命名 1 首曲目'), findsOneWidget);
  });

  testWidgets('SAF content organize plans, moves natively, and commits', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const oldPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fold.mp3';
    const newPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsinger%2Fnew.mp3';
    final api = _OrganizeApi();
    final old = _track(oldPath, title: 'Old Title', artist: '歌手', album: '专辑');
    final newTrack = old.withPath(newPath);
    api.libraryTracks = [newTrack];
    api.planBuilder = (paths) => [
      ContentOrganizePlanItem(
        path: paths.single,
        status: 'ready',
        base: 'root',
        relativePath: '歌手/歌手 - Old Title.mp3',
      ),
    ];
    api.contentSummaryBuilder = (paths, moves) => TrackOrganizeSummary(
      renamed: moves.length,
      unchanged: 0,
      skipped: 0,
      failed: 0,
      batchId: 11,
      results: [
        for (final move in moves)
          TrackOrganizeItemResult(
            path: move.oldPath,
            newPath: move.newPath,
            status: 'renamed',
          ),
      ],
    );
    final channelCalls = <MethodCall>[];
    const channel = MethodChannel('qilv/android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          channelCalls.add(call);
          if (call.method == 'organizeTrackDocument') {
            return {
              'status': 'renamed',
              'oldPath': oldPath,
              'newPath': newPath,
              'oldRelativePath': 'old.mp3',
              'newRelativePath': '歌手/歌手 - Old Title.mp3',
            };
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [old], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();

    expect(api.planCalls, hasLength(1));
    expect(api.planCalls.single.paths, [oldPath]);
    expect(channelCalls.single.method, 'organizeTrackDocument');
    expect(channelCalls.single.arguments, {
      'uri': oldPath,
      'base': 'root',
      'relativePath': '歌手/歌手 - Old Title.mp3',
    });
    expect(api.calls, hasLength(1));
    expect(api.calls.single.paths, isEmpty);
    expect(api.calls.single.contentMoves, hasLength(1));
    expect(api.calls.single.contentMoves.single.oldPath, oldPath);
    expect(api.calls.single.contentMoves.single.newPath, newPath);
    expect(api.calls.single.contentMoves.single.oldRelativePath, 'old.mp3');
    expect(
      api.calls.single.contentMoves.single.newRelativePath,
      '歌手/歌手 - Old Title.mp3',
    );
    expect(player.appliedRenames, {oldPath: newPath});
    expect(player.refreshedTracks.single.path, newPath);
    expect(find.text('整理完成'), findsOneWidget);
  });

  testWidgets('SAF content organize reports native conflicts without commit', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const oldPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fold.mp3';
    final api = _OrganizeApi();
    final old = _track(oldPath, title: 'Old Title', artist: '歌手', album: '专辑');
    api.planBuilder = (paths) => [
      ContentOrganizePlanItem(
        path: paths.single,
        status: 'ready',
        base: 'parent',
        relativePath: 'Old Title.mp3',
      ),
    ];
    const channel = MethodChannel('qilv/android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'organizeTrackDocument') {
            throw PlatformException(
              code: 'already_exists',
              message: 'Destination file already exists',
            );
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [old], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();

    expect(api.calls, isEmpty);
    expect(find.text('整理文件失败'), findsOneWidget);
    expect(find.textContaining('目标文件已存在，未覆盖。'), findsOneWidget);
    expect(player.appliedRenames, isNull);
  });

  testWidgets('SAF content undo restores natively before backend commit', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const oldPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fold.mp3';
    const newPath =
        'content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsinger%2Fnew.mp3';
    final api = _OrganizeApi();
    final old = _track(oldPath, title: 'Old Title');
    final newTrack = old.withPath(newPath);
    api.libraryTracks = [newTrack];
    api.planBuilder = (paths) => [
      ContentOrganizePlanItem(
        path: paths.single,
        status: 'ready',
        base: 'root',
        relativePath: 'singer/new.mp3',
      ),
    ];
    api.contentSummaryBuilder = (_, moves) => TrackOrganizeSummary(
      renamed: 1,
      unchanged: 0,
      skipped: 0,
      failed: 0,
      batchId: 12,
      results: [
        TrackOrganizeItemResult(
          path: oldPath,
          newPath: newPath,
          status: 'renamed',
        ),
      ],
    );
    api.undoPlanBuilder = (batchId) => TrackOrganizeUndoPlan(
      batchId: batchId,
      moves: const [
        TrackOrganizeUndoMove(
          position: 1,
          kind: 'content',
          oldPath: oldPath,
          newPath: newPath,
          oldRelativePath: 'old.mp3',
          newRelativePath: 'singer/new.mp3',
        ),
      ],
    );
    api.undoBuilder = () => TrackOrganizeUndoSummary(
      batchId: 12,
      restored: 1,
      failed: 0,
      results: const [
        TrackOrganizeUndoItemResult(
          path: newPath,
          restoredPath: oldPath,
          status: 'restored',
        ),
      ],
    );
    api.onUndo = () => api.libraryTracks = [old];
    final calls = <MethodCall>[];
    const channel = MethodChannel('qilv/android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'organizeTrackDocument') {
            return {
              'status': 'renamed',
              'oldPath': oldPath,
              'newPath': newPath,
              'oldRelativePath': 'old.mp3',
              'newRelativePath': 'singer/new.mp3',
            };
          }
          if (call.method == 'restoreTrackDocument') {
            return {
              'status': 'restored',
              'restoredPath': oldPath,
              'relativePath': 'old.mp3',
            };
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final player = _FakePlayerController();
    await tester.pumpWidget(_batchApp(api, [old], player));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '整理文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '开始整理'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '撤销本次整理'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '撤销整理'));
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method), [
      'organizeTrackDocument',
      'restoreTrackDocument',
    ]);
    expect(calls.last.arguments, {'uri': newPath, 'relativePath': 'old.mp3'});
    expect(api.undoPlanCalls, [12]);
    expect(api.undoCalls, [12]);
    expect(api.lastRestores, hasLength(1));
    expect(api.lastRestores.single.path, newPath);
    expect(api.lastRestores.single.restoredPath, oldPath);
    expect(api.lastFailures, isEmpty);
    expect(player.appliedRenames, {newPath: oldPath});
    expect(player.refreshedTracks.single.path, oldPath);
  });
}
