import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/app_bootstrap.dart';
import 'package:qilv/features/shared/qilv_logo.dart';
import 'package:qilv/main.dart';

void main() {
  testWidgets('core splash uses the animated app logo', (tester) async {
    await tester.pumpWidget(const CoreSplashApp());
    final logo = tester.widget<QilvAnimatedLogo>(find.byType(QilvAnimatedLogo));
    expect(logo.size, 82);
    expect(logo.animate, isTrue);
    expect(tester.takeException(), isNull);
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
