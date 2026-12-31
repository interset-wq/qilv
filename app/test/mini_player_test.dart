import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/shell/mini_player.dart';

const _track = LocalTrack(
  path: '/music/test.flac',
  title: '测试歌曲',
  artist: '测试歌手',
  album: '测试专辑',
  format: 'flac',
  size: 1024,
  duration: 200,
  favorite: false,
);

Widget _app({
  required Future<void> Function() onToggle,
  required Future<void> Function() onNext,
  required Future<void> Function() onPrevious,
}) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.bottomCenter,
      child: MiniPlayer(
        track: _track,
        playing: false,
        position: const Duration(seconds: 20),
        duration: const Duration(seconds: 200),
        onToggle: onToggle,
        onNext: onNext,
        onPrevious: onPrevious,
        onOpen: () {},
        onOpenQueue: () {},
      ),
    ),
  ),
);

void main() {
  testWidgets('mini player puts next button right of play and swipes tracks', (
    tester,
  ) async {
    var toggles = 0;
    var nexts = 0;
    var previouses = 0;
    await tester.pumpWidget(
      _app(
        onToggle: () async => toggles++,
        onNext: () async => nexts++,
        onPrevious: () async => previouses++,
      ),
    );

    final playX = tester.getCenter(find.byTooltip('播放')).dx;
    final nextX = tester.getCenter(find.byTooltip('下一首')).dx;
    expect(nextX, greaterThan(playX));

    await tester.tap(find.byTooltip('播放'));
    expect(toggles, 1);
    expect(find.text('3'), findsNothing);
    await tester.tap(find.byTooltip('下一首'));
    expect(nexts, 1);

    await tester.fling(find.byType(MiniPlayer), const Offset(-220, 0), 1000);
    await tester.pumpAndSettle();
    expect(nexts, 2);

    await tester.fling(find.byType(MiniPlayer), const Offset(220, 0), 1000);
    await tester.pumpAndSettle();
    expect(previouses, 1);
    expect(toggles, 1);
  });
}
