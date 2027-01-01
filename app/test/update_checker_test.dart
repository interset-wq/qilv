import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qilv/core/update_checker.dart';

void main() {
  test('compareVersions orders dotted versions', () {
    expect(compareVersions('3.1.0', '3.0.0'), greaterThan(0));
    expect(compareVersions('v3.0.0', '3.0'), 0);
    expect(compareVersions('3.0.0+18', '3.0.0'), 0);
    expect(compareVersions('2.9.9', '3.0.0'), lessThan(0));
  });

  test('checkForUpdates reports newer and current releases', () async {
    final client = MockClient((request) async {
      expect(request.headers['User-Agent'], 'QILV');
      return http.Response(
        jsonEncode({
          'tag_name': 'v3.1.0',
          'html_url': 'https://github.com/interset-wq/qilv/releases/tag/v3.1.0',
          'name': 'QILV 3.1.0',
          'published_at': '2027-01-01T00:00:00Z',
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final result = await checkForUpdates(
      currentVersion: '3.0.0',
      client: client,
    );
    expect(result.hasUpdate, isTrue);
    expect(result.latestVersion, '3.1.0');
    expect(
      result.releaseUrl,
      'https://github.com/interset-wq/qilv/releases/tag/v3.1.0',
    );

    final current = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'tag_name': 'v3.0.0',
          'html_url': 'https://github.com/interset-wq/qilv/releases/tag/v3.0.0',
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    final upToDate = await checkForUpdates(
      currentVersion: '3.0.0',
      client: current,
    );
    expect(upToDate.hasUpdate, isFalse);
  });

  test('checkForUpdates throws friendly errors', () async {
    final failing = MockClient((_) async => http.Response('error', 503));
    expect(
      () => checkForUpdates(currentVersion: '3.0.0', client: failing),
      throwsA(isA<UpdateCheckException>()),
    );
    final missing = MockClient((_) async => http.Response('', 404));
    expect(
      () => checkForUpdates(currentVersion: '3.0.0', client: missing),
      throwsA(isA<UpdateCheckException>()),
    );
  });
}
