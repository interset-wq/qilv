import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/app_bootstrap.dart';

void main() {
  test('generated API tokens are unique URL-safe 256-bit secrets', () {
    final first = generateApiToken(Random(1));
    final second = generateApiToken(Random(2));

    expect(first, isNot(second));
    expect(first.length, 43);
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(first), isTrue);
    expect(base64Url.decode('$first=').length, 32);
  });
}
