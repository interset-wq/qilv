import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/volume_normalization.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _localTrack = LocalTrack(
  path: '/music/test.flac',
  title: '测试',
  artist: '歌手',
  album: '专辑',
  format: 'flac',
  size: 1024,
  duration: 200,
  favorite: false,
);

const _remoteTrack = LocalTrack(
  path: '',
  title: '测试',
  artist: '歌手',
  album: '专辑',
  format: 'ogg',
  size: 0,
  duration: 200,
  favorite: false,
  remoteSource: 'qq',
  remoteId: 'song-1',
  remoteQuality: 'auto',
  remotePayload: {'id': 'song-1', 'name': '测试', 'source': 'qq'},
);

void main() {
  test('loudness normalization converts LUFS and respects peak headroom', () {
    expect(
      VolumeNormalizationService.volumePercentFor(lufs: -16, peakDbfs: -1),
      closeTo(100, .001),
    );
    expect(
      VolumeNormalizationService.volumePercentFor(lufs: -8, peakDbfs: -1),
      closeTo(39.81, .05),
    );
    expect(
      VolumeNormalizationService.volumePercentFor(lufs: -24, peakDbfs: -2),
      closeTo(112.20, .05),
    );
    expect(
      VolumeNormalizationService.volumePercentFor(lufs: -30, peakDbfs: -20),
      closeTo(199.53, .05),
    );
  });

  test('volume normalization analyses once and caches the result', () async {
    SharedPreferences.setMockInitialValues({});
    var analyses = 0;
    Future<Map<String, dynamic>?> analyzer({
      required String source,
      required Map<String, String> headers,
      required int maxSeconds,
    }) async {
      analyses++;
      expect(headers['Referer'], 'https://example.test/');
      expect(maxSeconds, VolumeNormalizationService.analysisSeconds);
      return {'lufs': -10.0, 'peakDbfs': -1.0};
    }

    final service = VolumeNormalizationService(analyzer: analyzer);
    final first = await service.volumeFor(
      _remoteTrack,
      path: 'https://cdn.example/song.ogg',
      headers: {'Referer': 'https://example.test/'},
    );
    final second = await service.volumeFor(
      _remoteTrack,
      path: 'https://cdn.example/song-refreshed.ogg',
      headers: {'Referer': 'https://example.test/'},
    );
    expect(analyses, 1);
    expect(first, closeTo(50.12, .05));
    expect(second, first);

    final reloaded = VolumeNormalizationService(
      analyzer:
          ({
            required String source,
            required Map<String, String> headers,
            required int maxSeconds,
          }) async {
            fail('cached loudness should be reused');
          },
    );
    final cached = await reloaded.volumeFor(
      _remoteTrack,
      path: 'https://cdn.example/again.ogg',
      headers: const {},
    );
    expect(cached, first);
  });

  test(
    'failed analysis falls back to unity and avoids repeated retries',
    () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2027, 1, 1).millisecondsSinceEpoch;
      var analyses = 0;
      final service = VolumeNormalizationService(
        clock: () => DateTime.fromMillisecondsSinceEpoch(now),
        analyzer:
            ({
              required String source,
              required Map<String, String> headers,
              required int maxSeconds,
            }) async {
              analyses++;
              if (analyses == 1) throw StateError('unsupported stream');
              return {'lufs': -10.0, 'peakDbfs': -1.0};
            },
      );
      expect(
        await service.volumeFor(
          _localTrack,
          path: _localTrack.path,
          headers: const {},
        ),
        100,
      );
      expect(
        await service.volumeFor(
          _localTrack,
          path: _localTrack.path,
          headers: const {},
        ),
        100,
      );
      expect(analyses, 1);
      now += const Duration(hours: 7).inMilliseconds;
      expect(
        await service.volumeFor(
          _localTrack,
          path: _localTrack.path,
          headers: const {},
        ),
        closeTo(50.12, .05),
      );
      expect(analyses, 2);
    },
  );

  test('mixed provider queue normalizes each track independently', () async {
    SharedPreferences.setMockInitialValues({});
    const qqTrack = _remoteTrack;
    const neteaseTrack = LocalTrack(
      path: '',
      title: '另一首',
      artist: '歌手',
      album: '专辑',
      format: 'mp3',
      size: 0,
      duration: 180,
      favorite: false,
      remoteSource: 'netease',
      remoteId: 'song-2',
      remoteQuality: 'auto',
      remotePayload: {'id': 'song-2', 'name': '另一首', 'source': 'netease'},
    );
    final service = VolumeNormalizationService(
      analyzer:
          ({
            required String source,
            required Map<String, String> headers,
            required int maxSeconds,
          }) async => source.contains('qq')
          ? {'lufs': -8.0, 'peakDbfs': -1.0}
          : {'lufs': -15.0, 'peakDbfs': -1.0},
    );
    final qqVolume = await service.volumeFor(
      qqTrack,
      path: 'https://qq.example/song.ogg',
      headers: const {},
    );
    final neteaseVolume = await service.volumeFor(
      neteaseTrack,
      path: 'https://netease.example/song.mp3',
      headers: const {},
    );
    expect(qqVolume, closeTo(39.81, .05));
    expect(neteaseVolume, closeTo(89.13, .05));
    expect(qqVolume, isNot(closeTo(neteaseVolume, .5)));
  });

  test('local and remote tracks use distinct cache keys', () {
    expect(
      VolumeNormalizationService.cacheKeyFor(_localTrack),
      'l:/music/test.flac',
    );
    expect(
      VolumeNormalizationService.cacheKeyFor(_remoteTrack),
      'r:qq:song-1:auto:ogg',
    );
  });
}
