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
    expect(track.subtitle, 'QILV · First Light');
    expect(track.sizeLabel, '2.0 MB');
    expect(track.durationLabel, '3:06');
    expect(track.favorite, isTrue);
  });
}
