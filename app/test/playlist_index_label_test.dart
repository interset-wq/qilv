import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/features/shared/playlist_index_label.dart';
import 'package:qilv/theme/app_theme.dart';

void main() {
  testWidgets('playlist index labels keep three-digit numbers on one line', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Row(
            children: [
              PlaylistIndexLabel(
                value: 222,
                pad: true,
                width: 32,
                style: TextStyle(fontSize: 11),
              ),
              PlaylistIndexLabel(
                value: 222,
                width: 36,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('222', findRichText: false), findsNWidgets(2));
    for (final text in tester.widgetList<Text>(find.text('222'))) {
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
    }
    for (final element in find.text('222').evaluate()) {
      final renderBox = element.renderObject! as RenderBox;
      expect(renderBox.size.height, lessThan(40));
    }
  });
}
