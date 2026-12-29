import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/features/shared/state_views.dart';
import 'package:qilv/features/shell/keyboard_shortcuts.dart';

void main() {
  testWidgets('keyboard shortcuts switch tabs, control playback, and skip '
      'while typing', (tester) async {
    final selectedTabs = <int>[];
    var playPause = 0;
    var next = 0;
    var previous = 0;
    final seeks = <Duration>[];

    await tester.pumpWidget(
      MaterialApp(
        home: QilvKeyboardShortcuts(
          onSelectTab: selectedTabs.add,
          onPlayPause: () => playPause++,
          onNext: () => next++,
          onPrevious: () => previous++,
          onSeekBy: seeks.add,
          child: const Scaffold(
            body: Column(
              children: [
                TextField(key: Key('search')),
                Text('content'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(selectedTabs, [1]);
    expect(seeks, [const Duration(seconds: 5)]);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackPrevious);
    await tester.pump();
    expect(playPause, 1);
    expect(next, 1);
    expect(previous, 1);

    await tester.tap(find.byKey(const Key('search')));
    await tester.pump();
    expect(isTextEditingFocused(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(playPause, 1, reason: 'space must not play while typing');
    expect(next, 1);
  });

  testWidgets('shared state views expose semantics and retry actions', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(
                height: 120,
                child: QilvLoadingView(label: '正在读取曲库…'),
              ),
              QilvErrorBanner(message: '加载失败', onRetry: () => retries++),
              QilvEmptyState(
                icon: Icons.album_rounded,
                title: '还没有歌曲',
                message: '添加一个音乐文件夹',
                action: FilledButton(
                  onPressed: () {},
                  child: const Text('添加文件夹'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('正在读取曲库…'), findsOneWidget);
    expect(find.text('正在读取曲库…'), findsOneWidget);
    expect(find.text('加载失败'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '重试'));
    await tester.pump();
    expect(retries, 1);

    expect(find.text('还没有歌曲'), findsOneWidget);
    expect(find.text('添加一个音乐文件夹'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '添加文件夹'), findsOneWidget);
  });
}
