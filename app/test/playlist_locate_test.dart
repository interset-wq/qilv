import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/features/shared/playlist_locate.dart';
import 'package:qilv/theme/app_theme.dart';

class _LocateHarness extends StatefulWidget {
  const _LocateHarness();

  @override
  State<_LocateHarness> createState() => _LocateHarnessState();
}

class _LocateHarnessState extends State<_LocateHarness> {
  final _locator = PlaylistRowLocator();

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            controller: _locator.scroll,
            slivers: [
              SliverList.builder(
                itemCount: 40,
                itemBuilder: (context, index) => SizedBox(
                  key: _locator.keyFor(index),
                  height: 72,
                  child: Text('Row $index'),
                ),
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: FilledButton(
              onPressed: () => _locator.locate(0),
              child: const Text('Locate first'),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  testWidgets('row locator scans up from the bottom to an unmounted row', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(380, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const _LocateHarness()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Row 0'), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(find.text('Row 39'), findsOneWidget);
    expect(find.text('Row 0'), findsNothing);

    await tester.tap(find.text('Locate first'));
    await tester.pumpAndSettle();
    expect(find.text('Row 0'), findsOneWidget);
  });
}
