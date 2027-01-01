import 'package:flutter_test/flutter_test.dart';

import 'package:qilv/core/models.dart';

void main() {
  test('local track parser preserves metadata and formats display values', () {
    final track = LocalTrack.fromJson({
      'path': r'C:\Music\Morning.flac',
      'title': 'Morning',
      'artist': 'QILV',
      'album': 'First Light',
      'format': 'flac',
      'size': 2097152,
      'duration': 186,
      'favorite': true,
    });

    expect(track.filename, 'Morning.flac');
    expect(
      LocalTrack.fromJson({
        'path': 'content://media/external/audio/media/primary%3AMusic%2F晴天.mp3',
        'title': '晴天',
      }).filename,
      '晴天.mp3',
    );
    expect(track.subtitle, 'QILV · First Light');
    expect(track.sizeLabel, '2.0 MB');
    expect(track.durationLabel, '3:06');
    expect(track.favorite, isTrue);
    final restored = LocalTrack.fromJson(track.toJson());
    expect(restored.path, track.path);
    expect(restored.title, track.title);
    expect(restored.artist, track.artist);
    expect(restored.album, track.album);
    expect(restored.favorite, isTrue);
  });

  test('playback cache info formats cache usage and cap', () {
    const info = PlaybackCacheInfo(
      bytes: 3 * 1024 * 1024,
      count: 4,
      limit: 512 * 1024 * 1024,
    );
    expect(info.sizeLabel, '3.0 MB');
    expect(info.limitLabel, '512 MB');
    final parsed = PlaybackCacheInfo.fromJson({
      'bytes': 1024,
      'count': 1,
      'limit': 2048,
    });
    expect(parsed.sizeLabel, '1 KB');
    expect(parsed.count, 1);
  });
}
