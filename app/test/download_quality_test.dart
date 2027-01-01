import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/download_preferences.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/play_history.dart';
import 'package:qilv/core/project_info.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/features/online/online_common.dart';
import 'package:qilv/features/settings/settings_page.dart';
import 'package:qilv/features/shell/playback_actions.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QualityDownloadApi extends ApiClient {
  _QualityDownloadApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final List<String> createdQualities = [];

  @override
  Future<List<QualityOption>> sourceQualities(
    String source, {
    String cookie = '',
  }) async => const [
    QualityOption(
      value: 'standard',
      label: '标准音质',
      format: 'mp3',
      bitrate: 128,
      vip: false,
    ),
    QualityOption(
      value: 'lossless',
      label: '无损',
      format: 'flac',
      bitrate: 0,
      vip: true,
    ),
  ];

  @override
  Future<List<DownloadJob>> downloads() async => const [];

  @override
  Future<DownloadJob> createDownload({
    required String source,
    required RemoteTrack track,
    required String quality,
    String cookie = '',
  }) async {
    createdQualities.add(quality);
    return DownloadJob.fromJson({
      'id': 'job-${createdQualities.length}',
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
    });
  }
}

class _SettingsApi extends ApiClient {
  _SettingsApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<Map<String, dynamic>> librarySummary() async => const {
    'trackCount': 0,
    'favoriteCount': 0,
    'rootCount': 0,
  };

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

const _capability = SourceCapability(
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

OnlineController _online(_QualityDownloadApi api) => OnlineController(api)
  ..sources = const [
    MusicSource(
      id: 'mock',
      name: 'Mock',
      search: true,
      capabilities: _capability,
    ),
  ]
  ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');

const _remoteTrack = LocalTrack(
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
  remotePayload: {
    'id': 'song-1',
    'name': '测试在线歌曲',
    'artist': '测试歌手',
    'album': '测试专辑',
    'source': 'mock',
    'duration': 200,
  },
);

void _resetPreferences() {
  SharedPreferences.setMockInitialValues({});
  DownloadPreferences.instance.resetForTest();
}

void main() {
  testWidgets('download asks for quality before starting when unset', (
    tester,
  ) async {
    _resetPreferences();
    addTearDown(DownloadPreferences.instance.resetForTest);
    final api = _QualityDownloadApi();
    final online = _online(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => downloadPlaybackTrack(context, _remoteTrack),
                  child: const Text('下载'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('下载'));
    await tester.pumpAndSettle();

    expect(api.createdQualities, isEmpty);
    expect(find.text('选择下载音质'), findsOneWidget);
    expect(find.text('尚未设置默认音质，选择后开始下载。'), findsOneWidget);
    expect(find.text('无损'), findsOneWidget);
    expect(find.text('FLAC · VIP'), findsOneWidget);

    await tester.tap(find.text('无损'));
    await tester.pumpAndSettle();
    expect(api.createdQualities, ['lossless']);
    expect(find.textContaining('已加入下载队列'), findsOneWidget);
  });

  testWidgets('download uses the configured global quality without prompting', (
    tester,
  ) async {
    _resetPreferences();
    addTearDown(DownloadPreferences.instance.resetForTest);
    await DownloadPreferences.instance.setQuality('high');
    final api = _QualityDownloadApi();
    final online = _online(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => downloadPlaybackTrack(context, _remoteTrack),
                  child: const Text('下载'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('下载'));
    await tester.pumpAndSettle();

    expect(find.text('选择下载音质'), findsNothing);
    expect(api.createdQualities, ['high']);
  });

  testWidgets('batch download asks for quality before queueing tracks', (
    tester,
  ) async {
    _resetPreferences();
    addTearDown(DownloadPreferences.instance.resetForTest);
    final api = _QualityDownloadApi();
    final online = _online(api);
    const second = RemoteTrack(
      id: 'song-2',
      name: '第二首',
      artist: '测试歌手',
      album: '测试专辑',
      source: 'mock',
      duration: 180,
    );
    const first = RemoteTrack(
      id: 'song-1',
      name: '测试在线歌曲',
      artist: '测试歌手',
      album: '测试专辑',
      source: 'mock',
      duration: 200,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(value: online),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () =>
                      downloadRemoteTracks(context, const [first, second]),
                  child: const Text('批量下载'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('批量下载'));
    await tester.pumpAndSettle();

    expect(find.text('选择下载音质'), findsOneWidget);
    expect(find.text('2 首曲目 · Mock'), findsOneWidget);
    expect(api.createdQualities, isEmpty);

    await tester.tap(find.text('标准音质'));
    await tester.pumpAndSettle();
    expect(api.createdQualities, ['standard', 'standard']);
    expect(find.textContaining('已加入下载队列：2 首'), findsOneWidget);
  });

  test(
    'download preference load, update and persistence use global key',
    () async {
      SharedPreferences.setMockInitialValues({downloadQualityKey: 'lossless'});
      DownloadPreferences.instance.resetForTest();
      addTearDown(DownloadPreferences.instance.resetForTest);

      await DownloadPreferences.instance.load();
      expect(DownloadPreferences.instance.quality, 'lossless');

      await DownloadPreferences.instance.setQuality('higher');
      expect(DownloadPreferences.instance.quality, 'higher');
      expect(
        downloadQualityLabel(DownloadPreferences.instance.quality),
        '较高音质',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(downloadQualityKey), 'higher');
    },
  );

  testWidgets(
    'settings page exposes and updates the default download quality',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      _resetPreferences();
      addTearDown(DownloadPreferences.instance.resetForTest);
      final api = _SettingsApi();
      final settingsOnline = OnlineController(api);
      final settings = SettingsController();
      await settings.load();
      await tester.binding.setSurfaceSize(const Size(420, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<SettingsController>.value(value: settings),
            ChangeNotifierProvider<LibraryController>(
              create: (_) => LibraryController(api),
            ),
            ChangeNotifierProvider<OnlineController>.value(
              value: settingsOnline,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: SettingsPage(
              versionLoader: () async =>
                  const ProjectVersion(version: '1.0.0', buildNumber: '1'),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('下载音质'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('每次询问'), findsOneWidget);

      await tester.tap(find.text('下载音质'));
      await tester.pumpAndSettle();
      expect(find.text('默认下载音质'), findsOneWidget);

      await tester.tap(find.text('无损'));
      await tester.pumpAndSettle();
      expect(DownloadPreferences.instance.quality, 'lossless');
      expect(find.text('每次询问'), findsNothing);
      expect(find.text('无损'), findsOneWidget);
    },
  );
}
