import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/core/app_bootstrap.dart';
import 'package:qilv/main.dart';

void main() {
  testWidgets('core splash uses the app logo', (tester) async {
    await tester.pumpWidget(const CoreSplashApp());
    final image = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/brand/qilv-icon.png',
      ),
    );
    expect(image.width, 82);
    expect(image.height, 82);
  });

  test('generated API tokens are unique URL-safe 256-bit secrets', () {
    final first = generateApiToken(Random(1));
    final second = generateApiToken(Random(2));

    expect(first, isNot(second));
    expect(first.length, 43);
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(first), isTrue);
    expect(base64Url.decode('$first=').length, 32);
  });
}
