import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/download_preferences.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/shell/now_playing_more_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MoreApi extends ApiClient {
  _MoreApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  String? downloadedSource;
  String? downloadedQuality;

  @override
  Future<List<DownloadJob>> downloads() async => const [];

  @override
  Future<DownloadJob> createDownload({
    required String source,
    required RemoteTrack track,
    required String quality,
    String cookie = '',
    String filenameTemplate = '',
    String targetFormat = '',
    bool embedCover = true,
  }) async {
    downloadedSource = source;
    downloadedQuality = quality;
    return DownloadJob.fromJson({
      'id': 'job-1',
      'source': source,
      'songId': track.id,
      'name': track.name,
      'artist': track.artist,
      'album': track.album,
      'quality': quality,
      'format': 'mp3',
      'status': 'queued',
      'bytes': 0,
      'total': 0,
      'resumable': false,
    });
  }
}

SourceCapability _capability() => const SourceCapability(
  id: 'mock',
  name: 'Mock',
  search: true,
  metadata: true,
  stream: true,
  download: true,
  lyrics: true,
  login: 'none',
  region: '',
  rateLimit: '',
  authorization: '',
  notes: [],
);

final _remoteTrack = LocalTrack(
  path: 'https://stream.example/song.mp3',
  title: '测试在线歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  format: 'mp3',
  size: 0,
  duration: 200,
  favorite: false,
  remoteSource: 'mock',
  remoteId: 'song-1',
  remoteQuality: 'high',
  remotePayload: const {
    'id': 'song-1',
    'name': '测试在线歌曲',
    'artist': '测试歌手',
    'album': '测试专辑',
    'source': 'mock',
    'duration': 200,
  },
);

const _localTrack = LocalTrack(
  path: '/music/夜曲.mp3',
  title: '夜曲',
  artist: '周杰伦',
  album: '十一月的萧邦',
  format: 'mp3',
  size: 1024,
  duration: 225,
  favorite: false,
);

void main() {
  testWidgets(
    'now playing more sheet offers info, artist/album pages and download',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      DownloadPreferences.instance.resetForTest();
      addTearDown(DownloadPreferences.instance.resetForTest);
      await DownloadPreferences.instance.setQuality('high');
      final api = _MoreApi();
      final online = OnlineController(api)
        ..sources = [
          MusicSource(
            id: 'mock',
            name: 'Mock',
            search: true,
            capabilities: _capability(),
          ),
        ]
        ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');
      final library = LibraryController(api);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<LibraryController>.value(value: library),
            ChangeNotifierProvider<OnlineController>.value(value: online),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () =>
                        showNowPlayingMoreSheet(context, _remoteTrack),
                    child: const Text('打开更多'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开更多'));
      await tester.pumpAndSettle();

      expect(find.text('下载歌曲'), findsOneWidget);
      expect(find.text('歌曲信息'), findsOneWidget);
      expect(find.text('补全封面与校准信息'), findsNothing);
      expect(find.text('查看歌手'), findsOneWidget);
      expect(find.text('查看专辑'), findsOneWidget);
      expect(find.text('音源与音质'), findsOneWidget);

      await tester.tap(find.text('下载歌曲'));
      await tester.pumpAndSettle();
      expect(api.downloadedSource, 'mock');
      expect(api.downloadedQuality, 'high');
      expect(find.textContaining('已加入下载队列'), findsOneWidget);
    },
  );

  testWidgets('remote track more sheet shows completed download state', (
    tester,
  ) async {
    final api = _MoreApi();
    final online = OnlineController(api)
      ..sources = [
        MusicSource(
          id: 'mock',
          name: 'Mock',
          search: true,
          capabilities: _capability(),
        ),
      ]
      ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '')
      ..downloads = [
        DownloadJob.fromJson({
          'id': 'job-1',
          'source': 'mock',
          'songId': 'song-1',
          'name': '测试在线歌曲',
          'artist': '测试歌手',
          'album': '测试专辑',
          'quality': 'high',
          'format': 'mp3',
          'status': 'completed',
          'bytes': 4096,
          'total': 4096,
          'filePath': '/downloads/song.mp3',
        }),
      ];
    final library = LibraryController(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () =>
                      showNowPlayingMoreSheet(context, _remoteTrack),
                  child: const Text('打开已下载'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开已下载'));
    await tester.pumpAndSettle();

    expect(find.text('已下载'), findsOneWidget);
    expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
    expect(find.text('下载歌曲'), findsNothing);
  });

  testWidgets('local track more sheet offers cover and metadata calibration', (
    tester,
  ) async {
    final api = _MoreApi();
    final online = OnlineController(api);
    final library = LibraryController(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () =>
                      showNowPlayingMoreSheet(context, _localTrack),
                  child: const Text('打开本地更多'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开本地更多'));
    await tester.pumpAndSettle();

    expect(find.text('补全封面与校准信息'), findsOneWidget);
    expect(find.text('修正歌名、歌手、专辑并补全封面'), findsOneWidget);
    expect(find.text('歌曲信息'), findsOneWidget);
    expect(find.text('下载歌曲'), findsNothing);
  });
}
