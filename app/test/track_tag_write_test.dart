import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/download_preferences.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/core/tag_write.dart';
import 'package:qilv/features/library/local_tracks_batch_page.dart';
import 'package:qilv/features/library/track_row.dart';
import 'package:qilv/features/library/track_tag_actions.dart';
import 'package:qilv/theme/app_theme.dart';

class _TagApi extends ApiClient {
  // ignore: use_super_parameters
  _TagApi({http.Client? client})
    : super(baseUrl: 'http://127.0.0.1:1', token: 'test', client: client);

  final calls = <({List<String> paths, bool embedCover})>[];
  TagWriteSummary Function(List<String> paths)? summaryBuilder;

  @override
  Future<TagWriteSummary> embedLibraryTrackTags(
    List<String> paths, {
    required bool embedCover,
  }) async {
    calls.add((paths: List.of(paths), embedCover: embedCover));
    final custom = summaryBuilder;
    if (custom != null) return custom(paths);
    return TagWriteSummary(
      embedded: paths.length,
      skipped: 0,
      failed: 0,
      results: [
        for (final path in paths)
          TagWriteItemResult(path: path, status: 'embedded'),
      ],
    );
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
  @override
  LocalTrack? get current => null;

  @override
  List<LocalTrack> get queue => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LocalTrack _track(String path, {String format = ''}) => LocalTrack(
  path: path,
  title: path.split('/').last,
  artist: '歌手',
  album: '专辑',
  format: format.isEmpty ? path.split('.').last : format,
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

Widget _batchApp(_TagApi api, List<LocalTrack> tracks) {
  final library = LibraryController(api);
  return MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<LibraryController>.value(value: library),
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
  setUp(() {
    DownloadPreferences.instance.resetForTest();
  });

  test(
    'local tag writing supports filesystem and Android content tag formats',
    () {
      expect(supportsLocalTagWriting(_track('/music/a.mp3')), isTrue);
      expect(supportsLocalTagWriting(_track(r'C:\Music\a.flac')), isTrue);
      expect(supportsLocalTagWriting(_track('/music/a.m4a')), isTrue);
      expect(supportsLocalTagWriting(_track('/music/a.wav')), isFalse);
      expect(
        supportsLocalTagWriting(
          _track('content://media/external/audio/media/1', format: 'mp3'),
        ),
        isTrue,
      );
      expect(
        supportsLocalTagWriting(
          _track('content://media/external/audio/media/1', format: 'ogg'),
        ),
        isFalse,
      );
      expect(supportsLocalTagWriting(_remoteTrack), isFalse);
    },
  );

  testWidgets(
    'batch page writes selected supported tracks after confirmation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _TagApi();
      final tracks = [
        _track('/music/a.mp3'),
        _track('/music/b.flac'),
        _track('/music/c.wav'),
        _track('content://media/external/audio/media/4', format: 'mp3'),
      ];
      await tester.pumpWidget(_batchApp(api, tracks));
      await tester.pump();
      expect(find.text('写入标签'), findsOneWidget);

      await tester.tap(find.byType(Checkbox).at(1));
      await tester.tap(find.byType(Checkbox).at(3));
      await tester.pump();
      expect(find.text('已选择 2 / 4 首'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, '写入标签'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('写入 1 个本地音频文件的标签'), findsOneWidget);
      expect(find.textContaining('另有 1 首因格式不支持'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '写入'));
      await tester.pumpAndSettle();

      expect(api.calls, hasLength(1));
      expect(api.calls.single.paths, ['/music/a.mp3']);
      expect(api.calls.single.embedCover, isFalse);
      expect(find.text('已写入 1 首曲目的音频标签，跳过 1 首'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('cancelling tag write makes no API call', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _TagApi();
    final tracks = [_track('/music/a.mp3')];
    await tester.pumpWidget(_batchApp(api, tracks));
    await tester.pump();

    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '写入标签'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(api.calls, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('batch tag write reports per-track failures', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _TagApi()
      ..summaryBuilder = (paths) => TagWriteSummary(
        embedded: 1,
        skipped: 0,
        failed: 1,
        results: [
          TagWriteItemResult(path: paths.first, status: 'embedded'),
          TagWriteItemResult(
            path: paths.last,
            status: 'failed',
            code: 'tag_write_failed',
            message: 'raw technical error',
          ),
        ],
      );
    final tracks = [_track('/music/a.mp3'), _track('/music/b.flac')];
    await tester.pumpWidget(_batchApp(api, tracks));
    await tester.pump();

    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '写入标签'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '写入'));
    await tester.pumpAndSettle();

    expect(find.text('部分曲目写入失败'), findsOneWidget);
    expect(find.textContaining('已写入 1 首，跳过 0 首，失败 1 首'), findsOneWidget);
    expect(
      find.textContaining('b.flac：写入歌曲标签失败，文件可能不受支持或无法修改。'),
      findsOneWidget,
    );
    expect(find.textContaining('raw technical error'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, '知道了'));
    await tester.pumpAndSettle();
    expect(find.text('部分曲目写入失败'), findsNothing);
  });

  testWidgets('batch page hides tag action when no track is writable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _TagApi();
    final tracks = [
      _track('/music/c.wav'),
      _track('content://media/external/audio/media/4', format: 'ogg'),
    ];
    await tester.pumpWidget(_batchApp(api, tracks));
    await tester.pump();
    expect(find.text('写入标签'), findsNothing);
  });

  testWidgets('direct tag write rejects unsupported tracks before confirming', (
    tester,
  ) async {
    final api = _TagApi();
    final library = LibraryController(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () =>
                      writeTrackTagsToFiles(context, [_track('/music/c.wav')]),
                  child: const Text('写入'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('写入'));
    await tester.pumpAndSettle();
    expect(find.text('所选曲目中没有可写入标签的本地 MP3、FLAC 或 M4A 文件'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(api.calls, isEmpty);
  });

  testWidgets('track row exposes tag writing for supported local files', (
    tester,
  ) async {
    final api = _TagApi();
    final library = LibraryController(api);
    final track = _track('/music/a.mp3');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<PlayerController>.value(
            value: _FakePlayerController(),
          ),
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
    expect(find.text('写入音频标签'), findsOneWidget);
    await tester.tap(find.text('写入音频标签'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '写入'));
    await tester.pumpAndSettle();
    expect(api.calls, hasLength(1));
    expect(api.calls.single.paths, ['/music/a.mp3']);
    expect(find.text('已写入 1 首曲目的音频标签'), findsOneWidget);
  });

  testWidgets(
    'content URI tag write embeds through temp file and writes back',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final platformCalls = <MethodCall>[];
      final embedded = <String>[];
      final updatedSizes = <Map<String, dynamic>>[];
      const channel = MethodChannel('qilv/android');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            platformCalls.add(call);
            if (call.method == 'materializeTrack') {
              return '/tmp/qilv-content.mp3';
            }
            if (call.method == 'writeTrackContent') return true;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final client = MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'POST' &&
            path == '/api/v1/files/embed-metadata') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          embedded.add(body['path'] as String);
          expect(body['trackPath'], 'content://media/external/audio/media/9');
          return http.Response(
            jsonEncode({'size': 2048, 'coverEmbedded': true}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'POST' && path == '/api/v1/library/tracks/size') {
          updatedSizes.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'track': {
                'path': 'content://media/external/audio/media/9',
                'title': '内容歌曲',
                'artist': '歌手',
                'album': '专辑',
                'format': 'mp3',
                'size': 2048,
                'duration': 180,
                'favorite': false,
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final api = _TagApi(client: client);
      final library = LibraryController(api);
      final track = _track(
        'content://media/external/audio/media/9',
        format: 'mp3',
      ).withPath('content://media/external/audio/media/9');
      final contentTrack = LocalTrack(
        path: 'content://media/external/audio/media/9',
        title: '内容歌曲',
        artist: '歌手',
        album: '专辑',
        format: 'mp3',
        size: 1024,
        duration: 180,
        favorite: false,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<LibraryController>.value(value: library),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () =>
                        writeTrackTagsToFiles(context, [contentTrack]),
                    child: const Text('写入内容曲目'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('写入内容曲目'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 首为 Android 内容 URI 曲目'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '写入'));
      await tester.pumpAndSettle();

      expect(embedded, ['/tmp/qilv-content.mp3']);
      expect(updatedSizes, [
        {'path': 'content://media/external/audio/media/9', 'size': 2048},
      ]);
      expect(
        platformCalls.where((call) => call.method == 'materializeTrack'),
        hasLength(1),
      );
      final materialize = platformCalls.firstWhere(
        (call) => call.method == 'materializeTrack',
      );
      expect(materialize.arguments, {
        'uri': 'content://media/external/audio/media/9',
        'forceRefresh': true,
        'extension': 'mp3',
      });
      final write = platformCalls.firstWhere(
        (call) => call.method == 'writeTrackContent',
      );
      expect(write.arguments, {
        'uri': 'content://media/external/audio/media/9',
        'inputPath': '/tmp/qilv-content.mp3',
      });
      expect(find.text('已写入 1 首曲目的音频标签'), findsOneWidget);
      expect(track.path, 'content://media/external/audio/media/9');
    },
  );

  testWidgets('content URI tag write reports missing write permission', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const channel = MethodChannel('qilv/android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'materializeTrack') {
            return '/tmp/qilv-content.mp3';
          }
          if (call.method == 'writeTrackContent') {
            throw PlatformException(
              code: 'permission_denied',
              message: 'Write denied',
            );
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/files/embed-metadata') {
        return http.Response(
          jsonEncode({'size': 2048, 'coverEmbedded': false}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        jsonEncode({}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = _TagApi(client: client);
    final library = LibraryController(api);
    final contentTrack = LocalTrack(
      path: 'content://media/external/audio/media/9',
      title: '内容歌曲',
      artist: '歌手',
      album: '专辑',
      format: 'mp3',
      size: 1024,
      duration: 180,
      favorite: false,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () =>
                      writeTrackTagsToFiles(context, [contentTrack]),
                  child: const Text('写入内容曲目'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('写入内容曲目'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '写入'));
    await tester.pumpAndSettle();
    expect(find.text('写入音频标签失败'), findsOneWidget);
    expect(find.textContaining('没有该曲目或文件夹的写入权限'), findsOneWidget);
    expect(find.textContaining('已写入 0 首，跳过 0 首，失败 1 首'), findsOneWidget);
  });
}
