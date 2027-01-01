import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/core/stats.dart';
import 'package:qilv/core/stats_recorder.dart';
import 'package:qilv/features/toolbox/stats_page.dart';
import 'package:qilv/features/toolbox/track_stats_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _FakePlayer extends ChangeNotifier implements PlayerController {
  LocalTrack? _current;
  bool _playing = false;
  Duration _position = Duration.zero;

  @override
  LocalTrack? get current => _current;

  set current(LocalTrack? value) {
    _current = value;
    notifyListeners();
  }

  @override
  bool get playing => _playing;

  @override
  set playing(bool value) {
    _playing = value;
    notifyListeners();
  }

  @override
  Duration get position => _position;

  @override
  set position(Duration value) {
    _position = value;
    notifyListeners();
  }

  @override
  List<LocalTrack> get queue => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingApi extends ApiClient {
  _RecordingApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final List<Map<String, Object>> sessions = [];

  @override
  Future<void> recordListeningSession({
    required String sessionId,
    required LocalTrack track,
    required DateTime playedAt,
    required int listenedMs,
  }) async {
    sessions.add({
      'sessionId': sessionId,
      'title': track.title,
      'listenedMs': listenedMs,
    });
  }
}

List<ListeningHourStat> _hours() => [
  for (var hour = 0; hour < 24; hour++)
    ListeningHourStat(
      hour: hour,
      listenedMs: hour == 21 ? 600000 : 0,
      playCount: hour == 21 ? 3 : 0,
    ),
];

const _track = LocalTrack(
  path: '/music/a.flac',
  title: '歌曲 A',
  artist: '歌手甲',
  album: '专辑甲',
  format: 'flac',
  size: 1024,
  duration: 200,
  favorite: false,
);

class _StatsApi extends ApiClient {
  _StatsApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<ListeningStats> listeningStats({int? tzOffsetMinutes}) async {
    return ListeningStats(
      totalDurationMs: 11100000,
      totalPlays: 12,
      trackCount: 8,
      artistCount: 5,
      activeDays: 9,
      currentStreak: 4,
      longestStreak: 6,
      todayDurationMs: 600000,
      topTracks: const [
        ListeningTrackStat(
          trackKey: 'local:/music/a.flac',
          title: '歌曲 A',
          artist: '歌手甲',
          album: '专辑甲',
          source: 'local',
          listenedMs: 1800000,
          playCount: 6,
          lastPlayedAt: null,
        ),
      ],
      topArtists: const [
        ListeningArtistStat(
          artist: '歌手甲',
          listenedMs: 2400000,
          playCount: 8,
          trackCount: 3,
        ),
      ],
      hours: _hours(),
      platforms: const [
        ListeningPlatformStat(
          source: 'local',
          listenedMs: 6600000,
          playCount: 8,
        ),
        ListeningPlatformStat(
          source: 'netease',
          listenedMs: 4500000,
          playCount: 4,
        ),
      ],
      weekly: ListeningWeeklyRecap(
        startDate: '2026-01-05',
        endDate: '2026-01-11',
        totalDurationMs: 3600000,
        playCount: 5,
        activeDays: 3,
        topTrack: const ListeningTrackStat(
          trackKey: 'local:/music/a.flac',
          title: '歌曲 A',
          artist: '歌手甲',
          album: '专辑甲',
          source: 'local',
          listenedMs: 1800000,
          playCount: 2,
          lastPlayedAt: null,
        ),
        topArtist: const ListeningArtistStat(
          artist: '歌手甲',
          listenedMs: 2400000,
          playCount: 3,
          trackCount: 2,
        ),
        days: const [
          ListeningDayStat(
            date: '2026-01-05',
            listenedMs: 600000,
            playCount: 1,
          ),
          ListeningDayStat(date: '2026-01-06', listenedMs: 0, playCount: 0),
          ListeningDayStat(
            date: '2026-01-07',
            listenedMs: 1200000,
            playCount: 2,
          ),
          ListeningDayStat(date: '2026-01-08', listenedMs: 0, playCount: 0),
          ListeningDayStat(date: '2026-01-09', listenedMs: 0, playCount: 0),
          ListeningDayStat(
            date: '2026-01-10',
            listenedMs: 1800000,
            playCount: 2,
          ),
          ListeningDayStat(date: '2026-01-11', listenedMs: 0, playCount: 0),
        ],
      ),
      daily: const [],
    );
  }

  @override
  Future<ListeningTrackDetail> listeningTrackStats(
    String trackKey, {
    int? tzOffsetMinutes,
  }) async {
    return ListeningTrackDetail(
      trackKey: trackKey,
      title: '歌曲 A',
      artist: '歌手甲',
      album: '专辑甲',
      source: 'local',
      totalDurationMs: 1800000,
      playCount: 6,
      firstPlayedAt: DateTime.utc(2026, 1, 1, 12),
      lastPlayedAt: DateTime.utc(2026, 1, 8, 13, 21),
      daily: [
        for (var day = 1; day <= 30; day++)
          ListeningDayStat(
            date: '2026-01-${day.toString().padLeft(2, '0')}',
            listenedMs: day == 30 ? 300000 : 0,
            playCount: day == 30 ? 2 : 0,
          ),
      ],
      hours: _hours(),
    );
  }
}

void main() {
  test('listening duration formatting handles seconds through hours', () {
    expect(formatListenDuration(0), '0 分钟');
    expect(formatListenDuration(45000), '45 秒');
    expect(formatListenDuration(600000), '10 分钟');
    expect(formatListenDuration(3660000), '1 小时 1 分钟');
    expect(formatListenDuration(7200000), '2 小时');
  });

  test(
    'listening recorder flushes cumulative sessions without duplicating',
    () async {
      final api = _RecordingApi();
      final player = _FakePlayer();
      final recorder = ListeningRecorder(api, player);
      const second = LocalTrack(
        path: '/music/b.flac',
        title: '歌曲 B',
        artist: '歌手乙',
        album: '专辑乙',
        format: 'flac',
        size: 2048,
        duration: 180,
        favorite: false,
      );

      player.current = _track;
      player.playing = true;
      player.position = const Duration(seconds: 1);
      player.position = const Duration(seconds: 3);
      player.playing = false;
      await Future<void>.delayed(Duration.zero);
      expect(api.sessions, hasLength(1));
      expect(api.sessions.last['listenedMs'], 3000);
      final firstSession = api.sessions.last['sessionId'];

      // Resuming the same track continues the same listening session.
      player.playing = true;
      player.position = const Duration(seconds: 4);
      player.playing = false;
      await Future<void>.delayed(Duration.zero);
      expect(api.sessions, hasLength(2));
      expect(api.sessions.last['sessionId'], firstSession);
      expect(api.sessions.last['listenedMs'], 4000);

      // Switching tracks starts a new session with its own id.
      player.position = Duration.zero;
      player.current = second;
      player.playing = true;
      player.position = const Duration(seconds: 1);
      player.playing = false;
      await Future<void>.delayed(Duration.zero);
      expect(api.sessions.last['title'], '歌曲 B');
      expect(api.sessions.last['listenedMs'], 1000);
      expect(api.sessions.last['sessionId'], isNot(firstSession));
      recorder.dispose();
    },
  );

  testWidgets('stats page renders overview and opens track frequency detail', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _StatsApi();
    await tester.pumpWidget(
      Provider<ApiClient>.value(
        value: api,
        child: MaterialApp(theme: AppTheme.light(), home: const StatsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('听歌统计'), findsOneWidget);
    expect(find.text('3 小时 5 分钟'), findsOneWidget);
    expect(find.text('连续听歌'), findsOneWidget);
    expect(find.text('4 天'), findsOneWidget);
    expect(find.text('本周回顾'), findsOneWidget);
    expect(find.text('本周最常听'), findsOneWidget);
    expect(find.text('听歌时段'), findsWidgets);
    expect(find.text('最常在 21:00–22:00 听歌'), findsOneWidget);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('平台分布'),
      220,
      scrollable: scrollable,
    );
    expect(find.text('平台分布'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('本地'),
      160,
      scrollable: scrollable,
    );
    expect(find.text('本地'), findsOneWidget);
    expect(find.text('网易云音乐'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('常听音乐'),
      260,
      scrollable: scrollable,
    );
    expect(find.text('常听音乐'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('歌曲 A').last,
      180,
      scrollable: scrollable,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('歌曲 A').last);
    await tester.pumpAndSettle();
    expect(find.byType(TrackStatsPage), findsOneWidget);
    expect(find.text('播放次数'), findsOneWidget);
    expect(find.text('6 次'), findsOneWidget);
    expect(find.text('平均每次'), findsOneWidget);
    expect(find.text('5 分钟'), findsOneWidget);
    expect(find.text('最近 30 天频率'), findsOneWidget);
    expect(find.text('最常在 21:00–22:00 播放'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
