import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/playback_rate.dart';
import 'package:qilv/core/player_controller.dart';
import 'package:qilv/features/shell/playback_rate_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RatePlayer extends ChangeNotifier implements PlayerController {
  @override
  double playbackRate = 1.0;

  @override
  String get playbackRateLabel => formatPlaybackRate(playbackRate);

  @override
  Future<void> setPlaybackRate(double rate) async {
    final normalized = normalizePlaybackRate(rate);
    if (normalized == playbackRate) return;
    playbackRate = normalized;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('playback rate helpers format, clamp, and persist values', () async {
    expect(playbackRatePresets.first, 0.5);
    expect(playbackRatePresets.last, 3.0);
    expect(playbackRatePresets.contains(1.0), isTrue);
    expect(formatPlaybackRate(1.0), '1.0x');
    expect(formatPlaybackRate(0.75), '0.75x');
    expect(formatPlaybackRate(1.25), '1.25x');
    expect(formatPlaybackRate(1.5), '1.5x');
    expect(formatPlaybackRate(2.0), '2.0x');
    expect(formatPlaybackRate(1.334), '1.33x');
    expect(normalizePlaybackRate(0.1), 0.5);
    expect(normalizePlaybackRate(9), 3.0);
    expect(normalizePlaybackRate(double.nan), 1.0);
    expect(normalizePlaybackRate(1.256), 1.26);

    SharedPreferences.setMockInitialValues({});
    expect(await loadPlaybackRate(), 1.0);
    await savePlaybackRate(1.5);
    expect(await loadPlaybackRate(), 1.5);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('player.playbackRate.v1'), 1.5);
  });

  testWidgets('playback rate sheet selects presets and resets to normal', (
    tester,
  ) async {
    final player = _RatePlayer();
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerController>.value(
        value: player,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showPlaybackRateSheet(context),
                  child: const Text('打开倍速'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开倍速'));
    await tester.pumpAndSettle();
    expect(find.text('播放速度'), findsOneWidget);
    expect(find.text('恢复 1.0x'), findsNothing);
    for (final rate in playbackRatePresets) {
      expect(
        find.widgetWithText(ChoiceChip, formatPlaybackRate(rate)),
        findsOneWidget,
      );
    }

    final fastChip = find.widgetWithText(ChoiceChip, '1.5x');
    await tester.tap(fastChip);
    await tester.pumpAndSettle();
    expect(player.playbackRate, 1.5);
    expect(tester.widget<ChoiceChip>(fastChip).selected, isTrue);
    expect(find.text('恢复 1.0x'), findsOneWidget);

    await tester.tap(find.text('恢复 1.0x'));
    await tester.pumpAndSettle();
    expect(player.playbackRate, 1.0);
    expect(find.text('恢复 1.0x'), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '1.0x'))
          .selected,
      isTrue,
    );
  });
}
