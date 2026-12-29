import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/discovery_controller.dart';
import 'package:qilv/core/models.dart';

Map<String, dynamic> _catalog() => {
  'sources': [
    {
      'id': 'netease',
      'name': '网易云音乐',
      'search': true,
      'capabilities': {
        'id': 'netease',
        'name': '网易云音乐',
        'search': true,
        'searchAlbum': true,
        'searchPlaylist': true,
        'hotSongs': true,
        'category': true,
      },
      'status': {'state': 'online'},
    },
    {
      'id': 'qianqian',
      'name': '千千音乐',
      'search': true,
      'capabilities': {
        'id': 'qianqian',
        'name': '千千音乐',
        'search': true,
        'searchAlbum': true,
        'searchPlaylist': true,
        'hotSongs': false,
        'category': true,
      },
      'status': {'state': 'online'},
    },
    {
      'id': 'bilibili',
      'name': 'Bilibili',
      'search': true,
      'capabilities': {
        'id': 'bilibili',
        'name': 'Bilibili',
        'search': true,
        'searchAlbum': false,
        'searchPlaylist': true,
        'hotSongs': false,
        'category': false,
      },
      'status': {'state': 'online'},
    },
  ],
  'online': {'enabled': true, 'acceptedAt': 'now', 'notice': 'notice'},
};

void main() {
  test(
    'typed search filters eligible sources and preserves credentials',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' && request.url.path == '/api/v1/sources') {
          return http.Response(
            jsonEncode(_catalog()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/search/albums') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['query'], 'jazz');
          expect(body['sources'], ['netease', 'qianqian']);
          expect((body['credentials'] as Map)['netease'], 'cookie-netease');
          return http.Response(
            jsonEncode({
              'query': 'jazz',
              'type': 'album',
              'total': 1,
              'groups': [
                {
                  'source': 'netease',
                  'name': '网易云音乐',
                  'playlists': [
                    {
                      'id': 'alb-1',
                      'name': 'Blue Album',
                      'source': 'netease',
                      'track_count': 8,
                      'extra': {'type': 'album'},
                    },
                  ],
                },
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
      final controller = DiscoveryController(
        api,
        credentials: () => {'netease': 'cookie-netease'},
      );
      await controller.load();
      expect(controller.selectedSourceIds, {'netease', 'qianqian', 'bilibili'});

      await controller.setSearchKind(SearchKind.album);
      await controller.search('jazz');
      expect(controller.searchKind, SearchKind.album);
      expect(controller.groups, isEmpty);
      expect(controller.collectionGroups, hasLength(1));
      expect(
        controller.collectionGroups.first.playlists.first.name,
        'Blue Album',
      );
      expect(controller.collectionGroups.first.playlists.first.raw['extra'], {
        'type': 'album',
      });

      controller.toggleSource('netease', false);
      controller.toggleSource('qianqian', false);
      await controller.search('jazz');
      expect(controller.error, contains('不支持专辑搜索'));
      // bilibili supports playlists even though it does not support albums.
      await controller.setSearchKind(SearchKind.playlist);
      expect(controller.collectionGroups, isEmpty);
    },
  );

  test(
    'switching search kind re-runs the last query against playlists',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add('${request.method} ${request.url.path}');
        if (request.method == 'GET' && request.url.path == '/api/v1/sources') {
          return http.Response(
            jsonEncode(_catalog()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/api/v1/search') {
          return http.Response(
            jsonEncode({
              'query': 'lofi',
              'groups': [
                {
                  'source': 'netease',
                  'songs': [
                    {'id': 's1', 'name': 'Song', 'source': 'netease'},
                  ],
                },
              ],
              'total': 1,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/api/v1/search/playlists') {
          return http.Response(
            jsonEncode({
              'query': 'lofi',
              'type': 'playlist',
              'total': 1,
              'groups': [
                {
                  'source': 'netease',
                  'name': '网易云音乐',
                  'playlists': [
                    {'id': 'pl-1', 'name': 'Lofi Mix', 'source': 'netease'},
                  ],
                },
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
      final controller = DiscoveryController(api);
      await controller.load();
      await controller.search('lofi');
      expect(controller.groups, hasLength(1));
      await controller.setSearchKind(SearchKind.playlist);
      expect(controller.collectionGroups, hasLength(1));
      expect(controller.groups, isEmpty);
      expect(paths, contains('POST /api/v1/search/playlists'));
    },
  );
}
