import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';

void main() {
  test(
    'remote playlist import links completed downloads into the playlist',
    () async {
      final addedPaths = <String>[];
      var completed = false;
      var libraryRefreshes = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/playlists') {
          return http.Response(
            jsonEncode({'id': 7, 'name': 'Imported', 'trackCount': 0}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/downloads') {
          return http.Response(
            jsonEncode({
              'id': 'job-1',
              'source': 'netease',
              'songId': 's1',
              'name': '潮汐之间',
              'artist': '林屿',
              'album': '海岸线',
              'quality': 'auto',
              'format': 'mp3',
              'status': completed ? 'completed' : 'downloading',
              'bytes': completed ? 100 : 10,
              'total': 100,
              if (completed) 'filePath': '/data/downloads/tide.mp3',
            }),
            202,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/downloads') {
          return http.Response(
            jsonEncode({
              'downloads': [
                {
                  'id': 'job-1',
                  'source': 'netease',
                  'songId': 's1',
                  'name': '潮汐之间',
                  'artist': '林屿',
                  'album': '海岸线',
                  'quality': 'auto',
                  'format': 'mp3',
                  'status': completed ? 'completed' : 'downloading',
                  'bytes': completed ? 100 : 10,
                  'total': 100,
                  if (completed) 'filePath': '/data/downloads/tide.mp3',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/playlists/7/tracks') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          addedPaths.addAll(
            (body['paths'] as List).map((item) => item.toString()),
          );
          return http.Response(
            jsonEncode({'added': 1}),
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
      final controller = OnlineController(api)
        ..onLibraryChanged = () => libraryRefreshes++;
      const track = RemoteTrack(
        id: 's1',
        name: '潮汐之间',
        artist: '林屿',
        album: '海岸线',
        source: 'netease',
        duration: 200,
      );
      final result = await controller.importPlaylistFromRemote(
        name: 'Imported',
        tracks: const [track],
      );
      expect(result.playlist.id, 7);
      expect(result.queued, 1);
      expect(result.linked, 0);
      expect(addedPaths, isEmpty);

      completed = true;
      await controller.refreshDownloads();
      expect(addedPaths, ['/data/downloads/tide.mp3']);
      expect(libraryRefreshes, 1);
      // A second refresh must not link the same job twice.
      await controller.refreshDownloads();
      expect(addedPaths, hasLength(1));
    },
  );

  test(
    'batch download skips preview-only sources and reports failures',
    () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response('unexpected request', 500);
      });
      final api = ApiClient(
        baseUrl: 'http://test.local',
        token: 'token',
        client: client,
      );
      final controller = OnlineController(api)
        ..sources = const [
          MusicSource(
            id: 'spotify',
            name: 'Spotify',
            search: true,
            capabilities: SourceCapability(
              id: 'spotify',
              name: 'Spotify',
              search: true,
              metadata: true,
              stream: true,
              download: false,
              lyrics: true,
              login: 'cookie-optional',
              region: '',
              rateLimit: '',
              authorization: '',
              notes: [],
              previewOnly: true,
            ),
          ),
        ];
      const track = RemoteTrack(
        id: 's1',
        name: 'Preview',
        artist: 'Artist',
        album: '',
        source: 'spotify',
        duration: 30,
      );
      final result = await controller.downloadTracks(const [track]);
      expect(result.queued, 0);
      expect(result.failed, 1);
      expect(
        requests,
        0,
        reason: 'preview-only sources must not call download',
      );
    },
  );
}
