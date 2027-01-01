import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/notification_artwork.dart';

void main() {
  test('notification artwork URL uses the authenticated core endpoints', () {
    const remote = LocalTrack(
      path: '',
      title: '歌曲',
      artist: '歌手',
      album: '专辑',
      format: 'mp3',
      size: 0,
      duration: 200,
      favorite: false,
      remoteSource: 'netease',
      remoteId: '1',
      remotePayload: {'cover': 'https://img.example/cover.jpg'},
    );
    expect(notificationCoverUrl(remote), 'https://img.example/cover.jpg');
    expect(
      notificationArtworkRequest(
        cover: notificationCoverUrl(remote)!,
        baseUrl: 'http://127.0.0.1:43821/',
        source: 'netease',
      ).toString(),
      'http://127.0.0.1:43821/api/v1/covers?url=https%3A%2F%2Fimg.example%2Fcover.jpg&source=netease',
    );

    const local = LocalTrack(
      path: '/music/a.flac',
      title: '本地歌曲',
      artist: '',
      album: '',
      format: 'flac',
      size: 10,
      duration: 100,
      favorite: false,
      cover: '/api/v1/tracks/cover?path=%2Fmusic%2Fa.flac',
    );
    expect(
      notificationCoverUrl(local),
      '/api/v1/tracks/cover?path=%2Fmusic%2Fa.flac',
    );
    expect(
      notificationArtworkRequest(
        cover: notificationCoverUrl(local)!,
        baseUrl: 'http://127.0.0.1:43821',
      ).toString(),
      'http://127.0.0.1:43821/api/v1/tracks/cover?path=%2Fmusic%2Fa.flac',
    );
    expect(
      notificationArtworkRequest(cover: '', baseUrl: 'http://127.0.0.1:43821'),
      isNull,
    );
    expect(
      notificationArtworkRequest(
        cover: 'file:///tmp/a.png',
        baseUrl: 'http://127.0.0.1',
      ),
      isNull,
    );
  });
}
