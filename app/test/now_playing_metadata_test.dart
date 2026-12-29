import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/shell/now_playing_metadata.dart';

class _EmptyTracksApi extends ApiClient {
  _EmptyTracksApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => const [];
}

const _track = LocalTrack(
  path: '/music/test.flac',
  title: '测试歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  format: 'flac',
  size: 1024 * 1024 * 12,
  duration: 215,
  favorite: false,
);

Widget _app() => Provider<ApiClient>.value(
  value: _EmptyTracksApi(),
  child: MaterialApp(
    home: Scaffold(
      backgroundColor: const Color(0xFF152530),
      body: Center(child: NowPlayingMetadata(track: _track)),
    ),
  ),
);

void main() {
  testWidgets('now playing metadata shows separate artist and album', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    expect(find.text('测试歌曲'), findsOneWidget);
    expect(find.text('测试歌手'), findsOneWidget);
    expect(find.text('专辑 · 测试专辑'), findsOneWidget);

    await tester.tap(find.text('测试歌曲'));
    await tester.pumpAndSettle();
    expect(find.text('歌曲信息'), findsNothing);
    expect(find.text('歌手'), findsOneWidget);
    expect(find.text('专辑'), findsOneWidget);
    expect(find.text('本地曲库'), findsOneWidget);
    expect(find.text('FLAC'), findsOneWidget);
    expect(find.text('测试专辑'), findsWidgets);
  });

  testWidgets('artist and album open related collection pages', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('测试歌手'));
    await tester.pumpAndSettle();
    expect(find.text('歌手'), findsOneWidget);
    expect(find.text('没有找到相关曲目'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('专辑 · 测试专辑'));
    await tester.pumpAndSettle();
    expect(find.text('专辑'), findsOneWidget);
    expect(find.text('没有找到相关曲目'), findsOneWidget);
  });
}
