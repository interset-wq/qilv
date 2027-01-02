import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shell/now_playing_sheet.dart';
import 'package:qilv/theme/app_theme.dart';

const _remoteTrack = LocalTrack(
  path: 'https://stream.example/night.mp3',
  title: '夜曲',
  artist: '周杰伦',
  album: '十一月的萧邦',
  format: 'mp3',
  size: 0,
  duration: 225,
  favorite: false,
  remoteSource: 'mock',
  remoteId: 'song-1',
  remoteQuality: 'high',
  remotePayload: {
    'id': 'song-1',
    'name': '夜曲',
    'artist': '周杰伦',
    'album': '十一月的萧邦',
    'source': 'mock',
    'duration': 225,
  },
);

class _DownloadApi extends ApiClient {
  _DownloadApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  int createCalls = 0;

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
    createCalls++;
    throw StateError('completed download must not be restarted');
  }
}

class _FakePlayer extends ChangeNotifier implements PlayerController {
  _FakePlayer(this.current);

  @override
  final LocalTrack current;

  @override
  List<LocalTrack> get queue => [current];

  @override
  bool get playing => true;

  @override
  Duration get position => const Duration(seconds: 15);

  @override
  Duration get duration => const Duration(seconds: 225);

  @override
  bool get shuffle => false;

  @override
  PlaybackRepeat get repeat => PlaybackRepeat.all;

  @override
  bool get sleepActive => false;

  @override
  double get playbackRate => 1.0;

  @override
  Future<void> setPlaybackRate(double rate) async {}

  @override
  String get resolvedFormat => '';

  @override
  String get resolvedQuality => '';

  @override
  Object? get error => null;

  @override
  Future<void> seek(Duration value) async {}

  @override
  Future<void> toggle() async {}

  @override
  Future<void> previous() async {}

  @override
  Future<void> next() async {}

  @override
  void toggleShuffle() {}

  @override
  void cycleRepeat() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

DownloadJob _job({
  String status = 'completed',
  String source = 'mock',
  String songId = 'song-1',
  String quality = 'high',
}) => DownloadJob.fromJson({
  'id': 'job-1',
  'source': source,
  'songId': songId,
  'name': '夜曲',
  'artist': '周杰伦',
  'album': '十一月的萧邦',
  'quality': quality,
  'format': 'mp3',
  'status': status,
  'bytes': status == 'completed' ? 4096 : 2048,
  'total': 4096,
  'filePath': status == 'completed' ? '/downloads/night.mp3' : '',
  'resumable': true,
});

Widget _app(_DownloadApi api, OnlineController online, _FakePlayer player) =>
    MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider<OnlineController>.value(value: online),
        ChangeNotifierProvider<LibraryController>.value(
          value: LibraryController(api),
        ),
        ChangeNotifierProvider<PlayerController>.value(value: player),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: NowPlayingView(onClose: () {}, onOpenQueue: () {}),
        ),
      ),
    );

OnlineController _online(_DownloadApi api, List<DownloadJob> downloads) =>
    OnlineController(api)
      ..sources = [
        MusicSource(
          id: 'mock',
          name: 'Mock',
          search: true,
          capabilities: _capability(),
        ),
      ]
      ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '')
      ..downloads = downloads;

void main() {
  testWidgets('download icon switches to completed state after download', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _DownloadApi();
    final online = _online(api, [_job()]);
    await tester.pumpWidget(_app(api, online, _FakePlayer(_remoteTrack)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('已下载'), findsOneWidget);
    expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
    expect(find.text('下载'), findsNothing);

    await tester.tap(find.text('已下载'));
    await tester.pump();
    expect(api.createCalls, 0);
    expect(find.textContaining('已下载完成'), findsOneWidget);
  });

  testWidgets('download icon shows downloading state while job is active', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _DownloadApi();
    final online = _online(api, [_job(status: 'downloading')]);
    await tester.pumpWidget(_app(api, online, _FakePlayer(_remoteTrack)));
    await tester.pump();

    expect(find.text('下载中'), findsOneWidget);
    expect(find.byIcon(Icons.downloading_rounded), findsOneWidget);
    expect(find.text('已下载'), findsNothing);
  });

  testWidgets('download state only matches the current source and song', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _DownloadApi();
    final online = _online(api, [_job(songId: 'other-song')]);
    await tester.pumpWidget(_app(api, online, _FakePlayer(_remoteTrack)));
    await tester.pump();

    expect(find.text('下载'), findsOneWidget);
    expect(find.byIcon(Icons.download_rounded), findsOneWidget);
    expect(find.text('已下载'), findsNothing);
  });
}
