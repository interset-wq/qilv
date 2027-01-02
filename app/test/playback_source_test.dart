import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/playback_source.dart';

void main() {
  test(
    'local quality badge computes average bitrate from size and duration',
    () {
      const track = LocalTrack(
        path: '/music/a.flac',
        title: 'A',
        artist: 'Artist',
        album: 'Album',
        format: 'flac',
        size: 5 * 1024 * 1024,
        duration: 200,
        favorite: false,
      );
      expect(trackBitrateKbps(track), 210);
      expect(playbackQualityBadge(track), '210 kbps');
      expect(playbackQualityDetail(track), 'FLAC · 210 kbps');
      expect(trackSourceKey(track), 'local');

      const noDuration = LocalTrack(
        path: '/music/a.mp3',
        title: 'A',
        artist: '',
        album: '',
        format: 'mp3',
        size: 1000,
        duration: 0,
        favorite: false,
      );
      expect(playbackQualityBadge(noDuration), 'MP3');
    },
  );

  test(
    'remote quality badge prefers selected option bitrate over metadata',
    () {
      const track = LocalTrack(
        path: 'https://cdn.example/stream',
        title: 'Remote',
        artist: 'Singer',
        album: 'Album',
        format: 'mp3',
        size: 0,
        duration: 240,
        favorite: false,
        remoteSource: 'netease',
        remoteId: '42',
        remoteQuality: 'standard',
        remotePayload: {
          'name': 'Remote',
          'bitrate': 320,
          'ext': 'mp3',
          'size': 9600000,
        },
      );
      const options = [
        QualityOption(
          value: 'standard',
          label: '标准音质 128k',
          format: 'mp3',
          bitrate: 128,
          vip: false,
        ),
        QualityOption(
          value: 'lossless',
          label: '无损音质',
          format: 'flac',
          bitrate: 0,
          vip: true,
        ),
      ];
      expect(trackSourceKey(track), 'netease');
      expect(trackBitrateKbps(track), 320);
      expect(trackBitrateKbps(track, qualities: options), 128);
      expect(playbackQualityBadge(track, qualities: options), '128 kbps');
      expect(
        playbackQualityDetail(track, qualities: options),
        '标准音质 128k · MP3 · 128 kbps',
      );

      const lossless = LocalTrack(
        path: '',
        title: 'Remote',
        artist: 'Singer',
        album: '',
        format: '',
        size: 0,
        duration: 240,
        favorite: false,
        remoteSource: 'netease',
        remoteId: '43',
        remoteQuality: 'lossless',
        remotePayload: {'name': 'Remote', 'bitrate': 0, 'ext': 'flac'},
      );
      expect(playbackQualityBadge(lossless), '无损');
      expect(playbackQualityBadge(lossless, resolvedFormat: 'flac'), '无损');
      expect(
        playbackQualityBadge(
          lossless,
          resolvedFormat: 'mp3',
          resolvedQuality: 'high',
        ),
        'MP3',
      );
    },
  );

  test(
    'withRemoteQuality clears the resolved URL so the stream is refreshed',
    () {
      const remote = LocalTrack(
        path: 'https://cdn.example/expired',
        title: 'Remote',
        artist: '',
        album: '',
        format: 'mp3',
        size: 0,
        duration: 100,
        favorite: false,
        remoteSource: 'qq',
        remoteId: '7',
        remoteQuality: 'auto',
        remotePayload: {'id': '7'},
      );
      final updated = remote.withRemoteQuality('high');
      expect(updated.path, isEmpty);
      expect(updated.remoteQuality, 'high');
      expect(updated.remoteId, '7');
      expect(updated.remotePayload, remote.remotePayload);
    },
  );

  test(
    'bestSourceMatch requires title match and prefers artist and duration',
    () {
      const candidates = [
        RemoteTrack(
          id: '1',
          name: '晴天',
          artist: '周杰伦',
          album: '叶惠美',
          source: 'qq',
          duration: 269,
        ),
        RemoteTrack(
          id: '2',
          name: '晴天 (Live)',
          artist: '周杰伦',
          album: '演唱会',
          source: 'qq',
          duration: 280,
        ),
        RemoteTrack(
          id: '3',
          name: '七里香',
          artist: '周杰伦',
          album: '七里香',
          source: 'qq',
          duration: 299,
        ),
        RemoteTrack(
          id: '4',
          name: '晴天',
          artist: '周杰伦',
          album: '叶惠美',
          source: 'netease',
          duration: 269,
        ),
      ];
      final match = bestSourceMatch(
        candidates,
        title: '晴天',
        artist: '周杰伦',
        duration: 268,
        sourceId: 'qq',
      );
      expect(match?.id, '1');
      expect(
        bestSourceMatch(
          candidates,
          title: '完全不存在',
          artist: '周杰伦',
          duration: 200,
          sourceId: 'qq',
        ),
        isNull,
      );
      final live = bestSourceMatch(
        candidates.skip(1).take(1),
        title: '晴天',
        artist: '周杰伦',
        duration: 270,
        sourceId: 'qq',
      );
      expect(live?.id, '2');
    },
  );

  test('bestSourceMatch rejects mismatched artists and unrelated titles', () {
    const candidates = [
      RemoteTrack(
        id: 'wrong-artist',
        name: '摇滚圣徒',
        artist: '扁鹊心经',
        album: '翻唱合集',
        source: 'kugou',
        duration: 215,
      ),
      RemoteTrack(
        id: 'wrong-title',
        name: '扁鹊心经',
        artist: '周杰伦',
        album: '翻唱合集',
        source: 'kugou',
        duration: 215,
      ),
      RemoteTrack(
        id: 'correct',
        name: '摇滚圣徒',
        artist: '周杰伦',
        album: '专辑',
        source: 'kugou',
        duration: 214,
      ),
    ];
    expect(
      bestSourceMatch(
        candidates,
        title: '摇滚圣徒',
        artist: '周杰伦等歌手',
        duration: 215,
        sourceId: 'kugou',
      )?.id,
      'correct',
    );
    expect(
      bestSourceMatch(
        candidates.skip(2),
        title: '摇滚圣徒',
        artist: '周杰伦等歌手',
        duration: 215,
        sourceId: 'kugou',
      )?.id,
      'correct',
    );
    expect(
      bestSourceMatch(
        candidates.take(2),
        title: '摇滚圣徒',
        artist: '周杰伦等歌手',
        duration: 215,
        sourceId: 'kugou',
      ),
      isNull,
    );
    const unrelated = [
      RemoteTrack(
        id: 'medley',
        name: '摇滚圣徒',
        artist: '扁鹊心经',
        album: '',
        source: 'kugou',
        duration: 215,
      ),
    ];
    expect(
      bestSourceMatch(
        unrelated,
        title: '摇滚圣徒',
        artist: '周杰伦等歌手',
        duration: 215,
        sourceId: 'kugou',
      ),
      isNull,
    );
  });

  test(
    'remote bitrate falls back to provider CDN quality tag in stream URL',
    () {
      final tag = base64Url
          .encode(utf8.encode('mark=os_web,quality_exhigh'))
          .replaceAll('=', '');
      final track = LocalTrack(
        path: 'http://cdn.example/song.mp3?cdntag=$tag',
        title: 'Remote',
        artist: '',
        album: '',
        format: '',
        size: 0,
        duration: 188,
        favorite: false,
        remoteSource: 'netease',
        remoteId: '1',
        remoteQuality: 'auto',
        remotePayload: {'id': '1', 'bitrate': 0, 'size': 0},
      );
      expect(trackBitrateKbps(track), 320);
      expect(playbackQualityBadge(track, resolvedFormat: 'mp3'), '320 kbps');

      final losslessTag = base64Url
          .encode(utf8.encode('mark=os_web,quality_lossless'))
          .replaceAll('=', '');
      final lossless = track.withPath(
        'http://cdn.example/song.flac?cdntag=$losslessTag',
      );
      expect(trackBitrateKbps(lossless), 0);
      expect(playbackQualityBadge(lossless, resolvedFormat: 'flac'), '无损');
    },
  );

  test(
    'source-switched remote track still matches original playlist entry',
    () {
      const original = RemoteTrack(
        id: '100',
        name: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'netease',
        duration: 269,
      );
      const other = RemoteTrack(
        id: '7',
        name: '七里香',
        artist: '周杰伦',
        album: '七里香',
        source: 'netease',
        duration: 299,
      );
      const switched = LocalTrack(
        path: '',
        title: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        format: 'mp3',
        size: 0,
        duration: 270,
        favorite: false,
        remoteSource: 'qq',
        remoteId: '9001',
        remotePayload: {
          'id': '9001',
          'name': '晴天',
          'artist': '周杰伦',
          'source': 'qq',
          'duration': 270,
        },
      );
      expect(isCurrentRemoteTrack(switched, original), isTrue);
      expect(findCurrentRemoteIndex([other, original], switched), 1);
      expect(isCurrentRemoteTrack(switched, other), isFalse);
      const exact = RemoteTrack(
        id: '9001',
        name: '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        source: 'qq',
        duration: 270,
      );
      expect(findCurrentRemoteIndex([original, exact], switched), 1);

      const differentDuration = LocalTrack(
        path: '',
        title: '晴天',
        artist: '周杰伦',
        album: '',
        format: 'mp3',
        size: 0,
        duration: 60,
        favorite: false,
        remoteSource: 'qq',
        remoteId: '2',
        remotePayload: {'id': '2'},
      );
      expect(isCurrentRemoteTrack(differentDuration, original), isFalse);
      const differentArtist = LocalTrack(
        path: '',
        title: '晴天',
        artist: '其他歌手',
        album: '',
        format: 'mp3',
        size: 0,
        duration: 269,
        favorite: false,
        remoteSource: 'qq',
        remoteId: '3',
        remotePayload: {'id': '3'},
      );
      expect(isCurrentRemoteTrack(differentArtist, original), isFalse);
    },
  );
}
