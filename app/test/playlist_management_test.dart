import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';

void main() {
  test(
    'library controller renames, removes tracks and deletes playlists',
    () async {
      final requests = <String>[];
      var name = 'Old Mix';
      var deleted = false;
      final client = MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        final headers = {'content-type': 'application/json; charset=utf-8'};
        if (request.method == 'PATCH' &&
            request.url.path == '/api/v1/playlists/7') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          name = body['name'] as String;
          return http.Response(
            jsonEncode({'id': 7, 'name': name, 'trackCount': 2}),
            200,
            headers: headers,
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/playlists/7/tracks/remove') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['paths'], ['/music/one.flac']);
          return http.Response(
            jsonEncode({'removed': 1}),
            200,
            headers: headers,
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/api/v1/playlists/7') {
          deleted = true;
          return http.Response(
            jsonEncode({'deleted': 7}),
            200,
            headers: headers,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/playlists') {
          return http.Response(
            jsonEncode({
              'playlists': deleted
                  ? []
                  : [
                      {'id': 7, 'name': name, 'trackCount': 1},
                    ],
            }),
            200,
            headers: headers,
          );
        }
        return http.Response('not found', 404);
      });
      final api = ApiClient(
        baseUrl: 'http://test.local',
        token: 'token',
        client: client,
      );
      final controller = LibraryController(api);
      const playlist = PlaylistInfo(id: 7, name: 'Old Mix', trackCount: 2);

      await controller.renamePlaylist(playlist, 'Late Night');
      expect(controller.playlists.single.name, 'Late Night');
      expect(controller.playlists.single.trackCount, 1);

      const track = LocalTrack(
        path: '/music/one.flac',
        title: 'One',
        artist: 'Artist',
        album: 'Album',
        format: 'flac',
        size: 10,
        duration: 120,
        favorite: false,
      );
      final removed = await controller.removeFromPlaylist(7, track);
      expect(removed, 1);
      expect(controller.playlists, hasLength(1));

      await controller.deletePlaylist(7);
      expect(controller.playlists, isEmpty);
      expect(requests, [
        'PATCH /api/v1/playlists/7',
        'GET /api/v1/playlists',
        'POST /api/v1/playlists/7/tracks/remove',
        'GET /api/v1/playlists',
        'DELETE /api/v1/playlists/7',
        'GET /api/v1/playlists',
      ]);
    },
  );
}
