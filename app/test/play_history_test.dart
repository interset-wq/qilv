import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/play_history.dart';

void main() {
  test('play history entries parse snapshots and relative labels', () {
    final playedAt = DateTime.now().subtract(const Duration(minutes: 12));
    final entry = PlayHistoryEntry.fromJson({
      'trackKey': 'remote:netease:42',
      'playCount': 3,
      'lastPlayedAt': playedAt.toUtc().toIso8601String(),
      'track': {
        'path': 'https://example.invalid/stream',
        'title': 'Cloud Song',
        'artist': 'Artist',
        'album': 'Album',
        'format': 'mp3',
        'size': 0,
        'duration': 210,
        'favorite': false,
        'remoteSource': 'netease',
        'remoteId': '42',
        'remotePayload': {'id': 42},
      },
    });

    expect(entry.trackKey, 'remote:netease:42');
    expect(entry.playCount, 3);
    expect(entry.track.isRemote, isTrue);
    expect(entry.track.remoteSource, 'netease');
    expect(entry.track.remotePayload?['id'], 42);
    expect(entry.playedLabel, '12 分钟前');
  });

  test('history tracks merge fresh local metadata and favorite state', () {
    final controller = LibraryController(
      ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test'),
    );
    const snapshot = LocalTrack(
      path: '/music/a.flac',
      title: 'Old Title',
      artist: 'Artist',
      album: 'Album',
      format: 'flac',
      size: 100,
      duration: 180,
      favorite: false,
    );
    const fresh = LocalTrack(
      path: '/music/a.flac',
      title: 'New Title',
      artist: 'Artist',
      album: 'Album',
      format: 'flac',
      size: 100,
      duration: 180,
      favorite: false,
    );
    const remote = LocalTrack(
      path: 'https://example.invalid/stream',
      title: 'Remote',
      artist: 'Artist',
      album: '',
      format: '',
      size: 0,
      duration: 120,
      favorite: false,
      remoteSource: 'kuwo',
      remoteId: '9',
      remotePayload: {'rid': 9},
    );
    controller.tracks = [fresh];
    controller.favorites = [fresh.withFavorite(true)];
    controller.history = [
      const PlayHistoryEntry(
        trackKey: 'local:/music/a.flac',
        track: snapshot,
        playCount: 2,
        lastPlayedAt: null,
      ),
      const PlayHistoryEntry(
        trackKey: 'remote:kuwo:9',
        track: remote,
        playCount: 1,
        lastPlayedAt: null,
      ),
    ];

    final resolved = controller.historyTracks;
    expect(resolved, hasLength(2));
    expect(resolved[0].title, 'New Title');
    expect(resolved[0].favorite, isTrue);
    expect(resolved[1].isRemote, isTrue);
    expect(resolved[1].title, 'Remote');
  });
}
