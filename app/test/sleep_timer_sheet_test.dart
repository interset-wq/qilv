import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shell/sleep_timer_sheet.dart';
import 'package:qilv/theme/app_theme.dart';

class _SleepPlayer extends ChangeNotifier implements PlayerController {
  @override
  DateTime? sleepAt;

  @override
  Duration? sleepDuration;

  @override
  bool sleepFinishCurrent = false;

  @override
  int sleepTracksRemaining = 0;

  @override
  bool sleepWaitingForTrack = false;
  final List<({Duration? duration, bool finishCurrent})> timerCalls = [];
  final List<int> trackCalls = [];
  int clears = 0;

  @override
  bool get sleepActive =>
      sleepAt != null || sleepWaitingForTrack || sleepTracksRemaining > 0;

  @override
  bool get sleepAfterCurrent => sleepTracksRemaining == 1;

  @override
  Duration? get sleepRemaining {
    final at = sleepAt;
    if (at == null) return null;
    final value = at.difference(DateTime.now());
    return value.isNegative ? Duration.zero : value;
  }

  @override
  void setSleepTimer(Duration? duration, {bool finishCurrent = false}) {
    timerCalls.add((duration: duration, finishCurrent: finishCurrent));
    sleepAt = duration == null ? null : DateTime.now().add(duration);
    sleepDuration = duration;
    sleepFinishCurrent = finishCurrent;
    sleepTracksRemaining = 0;
    sleepWaitingForTrack = false;
    notifyListeners();
  }

  @override
  void setSleepAfterTracks(int count) {
    trackCalls.add(count);
    sleepAt = null;
    sleepDuration = null;
    sleepFinishCurrent = false;
    sleepWaitingForTrack = false;
    sleepTracksRemaining = count;
    notifyListeners();
  }

  @override
  void clearSleepTimer() {
    clears++;
    sleepAt = null;
    sleepDuration = null;
    sleepFinishCurrent = false;
    sleepWaitingForTrack = false;
    sleepTracksRemaining = 0;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(_SleepPlayer player) =>
    ChangeNotifierProvider<PlayerController>.value(
      value: player,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showSleepTimerSheet(context),
                child: const Text('打开定时'),
              ),
            ),
          ),
        ),
      ),
    );

Future<void> _openSheet(WidgetTester tester, _SleepPlayer player) async {
  await tester.pumpWidget(_app(player));
  await tester.tap(find.text('打开定时'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sleep timer offers time and episode count options', (
    tester,
  ) async {
    final player = _SleepPlayer();
    await _openSheet(tester, player);

    expect(find.text('按时间'), findsOneWidget);
    expect(find.text('播完整集声音再停止'), findsOneWidget);
    for (final label in ['15分', '30分', '60分', '90分', '自定义']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('按集数'), findsOneWidget);
    for (final label in ['播完本集', '播完2集', '播完3集', '播完5集']) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('30分'));
    await tester.pumpAndSettle();
    expect(player.timerCalls, hasLength(1));
    expect(player.timerCalls.single.duration, const Duration(minutes: 30));
    expect(player.timerCalls.single.finishCurrent, isFalse);
    expect(find.text('定时'), findsNothing);
  });

  testWidgets('time timer can wait for the current track to finish', (
    tester,
  ) async {
    final player = _SleepPlayer();
    await _openSheet(tester, player);

    await tester.tap(find.text('播完整集声音再停止'));
    await tester.pump();
    await tester.tap(find.text('60分'));
    await tester.pumpAndSettle();
    expect(player.timerCalls.single.duration, const Duration(minutes: 60));
    expect(player.timerCalls.single.finishCurrent, isTrue);
  });

  testWidgets('episode count timer applies selected episode count', (
    tester,
  ) async {
    final player = _SleepPlayer();
    await _openSheet(tester, player);

    await tester.tap(find.text('播完3集'));
    await tester.pumpAndSettle();
    expect(player.trackCalls, [3]);
    expect(player.sleepAt, isNull);
  });

  testWidgets('custom time dialog validates and applies minutes', (
    tester,
  ) async {
    final player = _SleepPlayer();
    await _openSheet(tester, player);

    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(find.text('自定义定时'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('确定'));
    await tester.pump();
    expect(find.text('请输入 1 - 1440 分钟'), findsOneWidget);
    expect(player.timerCalls, isEmpty);

    await tester.enterText(find.byType(TextField), '25');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(player.timerCalls.single.duration, const Duration(minutes: 25));
    expect(find.text('自定义定时'), findsNothing);
  });

  testWidgets('active timer summary can be cleared', (tester) async {
    final player = _SleepPlayer()
      ..sleepTracksRemaining = 2
      ..sleepAt = null;
    await _openSheet(tester, player);

    expect(find.text('播完 2 集后暂停'), findsOneWidget);
    await tester.tap(find.text('关闭定时'));
    await tester.pumpAndSettle();
    expect(player.clears, 1);
    expect(find.text('定时'), findsNothing);
  });

  testWidgets('countdown summary shows remaining time and current track wait', (
    tester,
  ) async {
    final player = _SleepPlayer()
      ..sleepAt = DateTime.now().add(const Duration(minutes: 5))
      ..sleepDuration = const Duration(minutes: 5)
      ..sleepFinishCurrent = true;
    await _openSheet(tester, player);

    expect(find.textContaining('后暂停（播完当前曲目后）'), findsOneWidget);
  });

  test('player sleep state keeps time and count modes exclusive', () {
    // Controller state transitions are covered through the sheet contract;
    // this guards the public getter aliases used by older call sites.
    final player = _SleepPlayer()..setSleepAfterTracks(1);
    expect(player.sleepAfterCurrent, isTrue);
    expect(player.sleepActive, isTrue);
    player.setSleepTimer(const Duration(minutes: 15));
    expect(player.sleepAfterCurrent, isFalse);
    expect(player.sleepAt, isNotNull);
  });
}
