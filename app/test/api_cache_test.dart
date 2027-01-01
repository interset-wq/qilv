import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qilv/core/api_client.dart';

void main() {
  test(
    'discovery requests are cached and explicit refresh bypasses cache',
    () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        if (request.url.path == '/api/v1/sources/hot-songs') {
          return http.Response(
            jsonEncode({
              'songs': [
                {'id': 's1', 'name': '热歌', 'artist': '歌手', 'source': 'netease'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('not found', 404);
      });
      final api = ApiClient(
        baseUrl: 'http://test.local',
        token: 'token',
        client: client,
      );

      final first = await api.sourceHotSongs('netease', limit: 10);
      final second = await api.sourceHotSongs('netease', limit: 10);
      expect(first.single.name, '热歌');
      expect(second.single.id, 's1');
      expect(requests, 1);

      await api.sourceHotSongs('netease', limit: 10, refresh: true);
      expect(requests, 2);

      await api.sourceHotSongs('netease', limit: 10, cookie: 'other');
      expect(requests, 3);
      await api.sourceHotSongs('netease', limit: 10, cookie: 'other');
      expect(requests, 3);
    },
  );

  test('concurrent identical requests share one in-flight call', () async {
    var requests = 0;
    final gate = Completer<void>();
    final client = MockClient((request) async {
      requests++;
      await gate.future;
      return http.Response(
        jsonEncode({
          'playlists': [
            {'id': 'p1', 'name': '推荐列表', 'source': 'qq'},
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = ApiClient(
      baseUrl: 'http://test.local',
      token: 'token',
      client: client,
    );

    final first = api.sourceRecommendedPlaylists('qq');
    final second = api.sourceRecommendedPlaylists('qq');
    gate.complete();
    final results = await Future.wait([first, second]);
    expect(results[0].single.name, '推荐列表');
    expect(results[1].single.id, 'p1');
    expect(requests, 1);
  });
}
