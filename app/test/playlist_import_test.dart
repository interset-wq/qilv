import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/m3u_import.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/toolbox/playlist_files_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _ImportApi extends ApiClient {
  _ImportApi(this.playlistItems)
    : super(baseUrl: 'http://127.0.0.1:1', token: 't');

  List<PlaylistInfo> playlistItems;
  M3uImportResult Function()? resultBuilder;
  final calls =
      <({String name, String basePath, String conflictMode, String content})>[];

  @override
  Future<List<PlaylistInfo>> playlists() async => playlistItems;

  @override
  Future<M3uImportResult> importPlaylistM3u({
    required String name,
    required String content,
    String basePath = '',
    String conflictMode = '',
  }) async {
    calls.add((
      name: name,
      content: content,
      basePath: basePath,
      conflictMode: conflictMode,
    ));
    return resultBuilder?.call() ??
        M3uImportResult(
          playlistId: 2,
          playlistName: name,
          imported: 1,
          added: 1,
          duplicates: 0,
          skipped: 0,
          mode: conflictMode == 'merge'
              ? 'merged'
              : conflictMode == 'replace'
              ? 'replaced'
              : conflictMode == 'rename'
              ? 'renamed'
              : 'created',
        );
  }
}

Widget _app(
  _ImportApi api,
  LibraryController library,
  M3uImportSelection picked,
) {
  return MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: api),
      ChangeNotifierProvider<LibraryController>.value(value: library),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: PlaylistFilesPage(pickM3u: () async => picked),
    ),
  );
}

void main() {
  testWidgets('existing playlist name asks how to handle M3U import conflict', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _ImportApi(const [
      PlaylistInfo(id: 1, name: 'Mix', trackCount: 3),
    ]);
    final library = LibraryController(api)..playlists = api.playlistItems;
    await tester.pumpWidget(
      _app(
        api,
        library,
        const M3uImportSelection(
          name: 'Mix',
          content: '#EXTM3U\n/music/b.mp3\n',
          basePath: '/music',
        ),
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, '导入 M3U'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('歌单「Mix」已存在'), findsOneWidget);
    expect(find.text('合并到现有歌单'), findsOneWidget);
    expect(find.text('创建新歌单'), findsOneWidget);
    expect(find.text('覆盖现有歌单'), findsOneWidget);

    api.resultBuilder = () => const M3uImportResult(
      playlistId: 1,
      playlistName: 'Mix',
      imported: 3,
      added: 2,
      duplicates: 1,
      skipped: 1,
      mode: 'merged',
    );
    await tester.tap(find.text('合并到现有歌单'));
    await tester.pumpAndSettle();
    expect(api.calls, hasLength(1));
    expect(api.calls.single.name, 'Mix');
    expect(api.calls.single.basePath, '/music');
    expect(api.calls.single.conflictMode, 'merge');
    expect(
      find.text('已合并到歌单「Mix」，新增 2 首曲目，1 首已在歌单中，1 项未匹配本地曲库'),
      findsOneWidget,
    );
  });

  testWidgets('M3U conflict can create a renamed playlist or cancel', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _ImportApi(const [
      PlaylistInfo(id: 1, name: 'Mix', trackCount: 3),
    ]);
    final library = LibraryController(api)..playlists = api.playlistItems;
    await tester.pumpWidget(
      _app(
        api,
        library,
        const M3uImportSelection(name: 'Mix', content: '/music/a.mp3'),
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, '导入 M3U'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);

    api.resultBuilder = () => const M3uImportResult(
      playlistId: 2,
      playlistName: 'Mix (2)',
      imported: 1,
      added: 1,
      duplicates: 0,
      skipped: 0,
      mode: 'renamed',
    );
    await tester.tap(find.widgetWithText(FilledButton, '导入 M3U'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('创建新歌单'));
    await tester.pumpAndSettle();
    expect(api.calls.single.conflictMode, 'rename');
    expect(find.text('歌单已存在，已创建「Mix (2)」并导入 1 首曲目'), findsOneWidget);
  });

  testWidgets('non-conflicting M3U imports without a dialog', (tester) async {
    final api = _ImportApi(const []);
    final library = LibraryController(api);
    await tester.pumpWidget(
      _app(
        api,
        library,
        const M3uImportSelection(
          name: 'Fresh',
          content: '#EXTM3U\n/music/a.mp3\n',
        ),
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, '导入 M3U'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已存在'), findsNothing);
    expect(api.calls.single.conflictMode, '');
    expect(find.text('已导入 1 首曲目'), findsOneWidget);
  });

  test('M3U result parsing and messages cover replace and empty imports', () {
    final parsed = M3uImportResult.fromJson({
      'playlist': {'id': 4, 'name': 'Mix', 'trackCount': 2},
      'imported': 2,
      'added': 2,
      'duplicates': 0,
      'skipped': 1,
      'missing': ['/missing.mp3'],
      'mode': 'replaced',
    });
    expect(parsed.playlistId, 4);
    expect(parsed.missing, ['/missing.mp3']);
    expect(
      m3uImportResultMessage(parsed, 'Fallback'),
      '已用 2 首曲目替换歌单「Mix」，1 项未匹配本地曲库',
    );
    const empty = M3uImportResult(
      playlistId: 1,
      playlistName: 'Fresh',
      imported: 0,
      added: 0,
      duplicates: 0,
      skipped: 0,
      mode: 'created',
    );
    expect(m3uImportResultMessage(empty, 'Fresh'), '已创建空歌单「Fresh」');
  });
}
