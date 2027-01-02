import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/discover/discover_widgets.dart';
import 'package:qilv/features/online/remote_collection_page.dart';
import 'package:qilv/theme/app_theme.dart';

class _SwitchedPlayerController extends ChangeNotifier
    implements PlayerController {
  _SwitchedPlayerController(this.current);

  @override
  final LocalTrack? current;

  @override
  List<LocalTrack> get queue => [?current];

  @override
  bool get playing => true;

  @override
  Duration get position => Duration.zero;

  @override
  Duration get duration => const Duration(seconds: 270);

  @override
  bool get shuffle => false;

  @override
  PlaybackRepeat get repeat => PlaybackRepeat.all;

  @override
  bool get sleepActive => false;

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

const _switchedTrack = LocalTrack(
  path: '',
  title: '晴天',
  artist: '周杰伦',
  album: '叶惠美',
  format: 'mp3',
  size: 0,
  duration: 270,
  favorite: false,
  remoteSource: 'qq',
  remoteId: '9001',
  remotePayload: {
    'id': '9001',
    'name': '晴天',
    'artist': '周杰伦',
    'album': '叶惠美',
    'source': 'qq',
    'duration': 270,
  },
);

void main() {
  testWidgets('playlist locate button finds original row after source switch', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(
            value: OnlineController(api),
          ),
          ChangeNotifierProvider<PlayerController>.value(
            value: _SwitchedPlayerController(_switchedTrack),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: RemoteCollectionPage(
            playlist: MusicPlaylist.fromRemotePlaylist(
              const RemotePlaylist(id: 'p1', name: '晴天歌单', source: 'netease'),
            ),
            initialTracks: const [
              RemoteTrack(
                id: '7',
                name: '七里香',
                artist: '周杰伦',
                album: '七里香',
                source: 'netease',
                duration: 299,
              ),
              RemoteTrack(
                id: '100',
                name: '晴天',
                artist: '周杰伦',
                album: '叶惠美',
                source: 'netease',
                duration: 269,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byTooltip('定位当前播放'), findsOneWidget);
    expect(find.byTooltip('当前播放不在本页'), findsNothing);
    await tester.tap(find.byTooltip('定位当前播放'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'playlist locate button finds first row after scrolling to bottom',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<ApiClient>.value(value: api),
            ChangeNotifierProvider<OnlineController>.value(
              value: OnlineController(api),
            ),
            ChangeNotifierProvider<PlayerController>.value(
              value: _SwitchedPlayerController(_switchedTrack),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: RemoteCollectionPage(
              playlist: MusicPlaylist.fromRemotePlaylist(
                const RemotePlaylist(id: 'p1', name: '歌单', source: 'netease'),
              ),
              initialTracks: [
                const RemoteTrack(
                  id: '9001',
                  name: '晴天',
                  artist: '周杰伦',
                  album: '叶惠美',
                  source: 'qq',
                  duration: 270,
                ),
                for (var i = 2; i <= 30; i++)
                  RemoteTrack(
                    id: '$i',
                    name: '歌曲$i',
                    artist: '歌手',
                    album: '专辑',
                    source: 'netease',
                    duration: 200,
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
      await tester.pumpAndSettle();
      expect(find.text('歌曲30'), findsOneWidget);
      final firstRow = find.descendant(
        of: find.byType(RemoteTrackRow),
        matching: find.text('晴天'),
      );
      expect(firstRow, findsNothing);

      await tester.tap(find.byTooltip('定位当前播放'));
      await tester.pumpAndSettle();
      expect(firstRow, findsOneWidget);
    },
  );
}
