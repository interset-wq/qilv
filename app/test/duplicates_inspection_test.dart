import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/toolbox/duplicates_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _IgnoreBackend {
  _DuplicateApi? api;
  final ignored = <Map<String, dynamic>>[];
  final removedGroups = <List<LocalTrack>>[];
  final ignoreBodies = <Map<String, dynamic>>[];
  final unignoreBodies = <Map<String, dynamic>>[];

  late final MockClient client = MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'GET' &&
        path == '/api/v1/toolbox/duplicates/ignored') {
      return _json({'groups': ignored});
    }
    if (request.method == 'POST' &&
        path == '/api/v1/toolbox/duplicates/ignore') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      ignoreBodies.add(body);
      final paths = (body['paths'] as List).cast<String>().toSet();
      final current = api;
      if (current != null) {
        final remaining = <List<LocalTrack>>[];
        for (final group in current.groups) {
          final matched = group.where((t) => paths.contains(t.path)).toList();
          if (matched.isEmpty) {
            remaining.add(group);
            continue;
          }
          removedGroups.add(group);
          ignored.add({
            'title': matched.first.title,
            'artist': matched.first.artist,
            'size': matched.first.size,
            'ignoredAt': DateTime(2027, 1, 2).toUtc().toIso8601String(),
          });
        }
        current.groups = remaining;
      }
      return _json({'ignored': 1});
    }
    if (request.method == 'POST' &&
        path == '/api/v1/toolbox/duplicates/unignore') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      unignoreBodies.add(body);
      ignored.removeWhere(
        (item) =>
            item['title'] == body['title'] &&
            item['artist'] == body['artist'] &&
            item['size'] == body['size'],
      );
      final current = api;
      if (current != null && removedGroups.isNotEmpty) {
        current.groups = [removedGroups.removeLast(), ...current.groups];
      }
      return _json({'restored': 1});
    }
    return http.Response('{}', 404);
  });

  static http.Response _json(Map<String, dynamic> body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

class _DuplicateApi extends ApiClient {
  _DuplicateApi(this.groups, {http.Client? client})
    : super(
        baseUrl: 'http://127.0.0.1:1',
        token: 't',
        client: client ?? _IgnoreBackend().client,
      );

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

  testWidgets('duplicates can be ignored and restored from the ignored list', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final backend = _IgnoreBackend();
    final api = _DuplicateApi([
      [_first, _second],
    ], client: backend.client);
    backend.api = api;
    final library = LibraryController(api);
    final player = _FakePlayerController();
    await tester.pumpWidget(_app(api, library, player));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('忽略此组重复候选'));
    await tester.pumpAndSettle();
    expect(backend.ignoreBodies, [
      {
        'paths': [_first.path, _second.path],
      },
    ]);
    expect(find.text('暂未发现明显的重复候选'), findsOneWidget);
    expect(find.text('已忽略 1'), findsOneWidget);
    expect(find.textContaining('已忽略这组候选'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));

    await tester.tap(find.text('已忽略 1'));
    await tester.pumpAndSettle();
    expect(find.text('已忽略的重复候选'), findsOneWidget);
    expect(find.text('《Long Song》 · Artist'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '恢复'));
    await tester.pumpAndSettle();
    expect(backend.unignoreBodies, [
      {'title': 'Long Song', 'artist': 'Artist', 'size': _first.size},
    ]);
    expect(find.text('已恢复这组候选的提示'), findsOneWidget);
    expect(find.text('暂未忽略任何候选'), findsOneWidget);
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
