import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/music_playlist.dart';
import 'package:qilv/core/models.dart';

const _localTrack = LocalTrack(
  path: '/music/a.flac',
  title: '本地歌曲',
  artist: '本地歌手',
  album: '本地专辑',
  format: 'flac',
  size: 1024,
  duration: 180,
  favorite: false,
);

const _remoteTrack = LocalTrack(
  path: '',
  title: '在线歌曲',
  artist: '在线歌手',
  album: '在线专辑',
  format: 'mp3',
  size: 0,
  duration: 200,
  favorite: false,
  remoteSource: 'netease',
  remoteId: 'r1',
  remoteQuality: 'auto',
  remotePayload: {
    'id': 'r1',
    'name': '在线歌曲',
    'artist': '在线歌手',
    'album': '在线专辑',
    'source': 'netease',
    'cover': 'https://cover.example/r1.jpg',
  },
);

void main() {
  test('local playlist adapts metadata, items, and editable capabilities', () {
    final playlist = MusicPlaylist.local(
      const PlaylistInfo(id: 7, name: '夜行歌单', trackCount: 1),
      tracks: const [_localTrack],
    );
    expect(playlist.id, 'local:7');
    expect(playlist.title, '夜行歌单');
    expect(playlist.kind, PlaylistKind.local);
    expect(playlist.kind.label, '本地歌单');
    expect(playlist.kind.isLocal, isTrue);
    expect(playlist.effectiveTrackCount, 1);
    expect(playlist.items.single.position, 0);
    expect(playlist.items.single.track.path, '/music/a.flac');
    expect(playlist.capabilities.canEdit, isTrue);
    expect(playlist.capabilities.persistent, isTrue);
    expect(playlist.sourceRef.collectionId, '7');
    expect(playlist.totalDuration, const Duration(seconds: 180));
  });

  test('queue, favorites, recent, and all tracks are system playlists', () {
    final queue = MusicPlaylist.queue(const [_localTrack, _remoteTrack]);
    expect(queue.kind, PlaylistKind.queue);
    expect(queue.kind.isLocal, isTrue);
    expect(queue.capabilities.canEdit, isTrue);
    expect(queue.capabilities.canEnqueue, isFalse);
    expect(queue.capabilities.persistent, isFalse);
    expect(queue.items.map((item) => item.position), [0, 1]);
    expect(queue.effectiveTrackCount, 2);
    expect(queue.totalDuration, const Duration(seconds: 380));

    expect(
      MusicPlaylist.favorites(const [_localTrack]).kind,
      PlaylistKind.favorites,
    );
    expect(MusicPlaylist.recent(const [_localTrack]).kind, PlaylistKind.recent);
    expect(
      MusicPlaylist.allTracks(const [_localTrack]).kind,
      PlaylistKind.allTracks,
    );
  });

  test('remote playlist and album preserve provider metadata and locator', () {
    const remote = RemotePlaylist(
      id: 'p1',
      name: '海岸歌单',
      source: 'netease',
      cover: 'https://cover.example/p1.jpg',
      trackCount: 12,
      playCount: 800,
      creator: '栖岸',
      description: '晚风与海浪',
      link: 'https://music.163.com/playlist?id=p1',
      raw: {
        'extra': {'specialid': '42'},
      },
    );
    final playlist = MusicPlaylist.fromRemotePlaylist(remote);
    expect(playlist.id, 'netease:remotePlaylist:p1');
    expect(playlist.kind, PlaylistKind.remotePlaylist);
    expect(playlist.coverUrl, 'https://cover.example/p1.jpg');
    expect(playlist.creator, '栖岸');
    expect(playlist.description, '晚风与海浪');
    expect(playlist.trackCount, 12);
    expect(playlist.playCount, 800);
    expect(playlist.extra, {'specialid': '42'});
    expect(playlist.loaded, isFalse);
    expect(playlist.sourceRef.hasCollection, isTrue);
    expect(playlist.sourceRef.collectionId, 'p1');
    expect(playlist.sourceRef.album, isFalse);
    expect(playlist.capabilities.canImport, isTrue);
    expect(playlist.capabilities.canDownload, isTrue);

    final album = MusicPlaylist.fromRemotePlaylist(remote, album: true);
    expect(album.kind, PlaylistKind.album);
    expect(album.sourceRef.album, isTrue);
    expect(album.id, 'netease:album:p1');
  });

  test('chart maps update frequency and source reference', () {
    const topList = RemoteTopList(
      id: 'top1',
      name: '飙升榜',
      source: 'qq',
      cover: 'https://cover.example/top.jpg',
      updateFrequency: '每日更新',
      trackCount: 50,
      playCount: 9000,
      description: '热度上升最快',
      extra: {'group': '官方'},
    );
    final chart = MusicPlaylist.fromTopList(topList);
    expect(chart.kind, PlaylistKind.chart);
    expect(chart.updateFrequency, '每日更新');
    expect(chart.trackCount, 50);
    expect(chart.playCount, 9000);
    expect(chart.extra['group'], '官方');
    expect(chart.sourceId, 'qq');
    expect(chart.sourceRef.sourceId, 'qq');
    expect(chart.sourceRef.collectionId, 'top1');
    expect(chart.capabilities.canRefresh, isTrue);
  });

  test('artist, album, and search playlists use query source refs', () {
    final artist = MusicPlaylist.artist('  测试 歌手 ', seedTrack: _remoteTrack);
    expect(artist.kind, PlaylistKind.artist);
    expect(artist.title, '测试 歌手');
    expect(artist.id, 'artist:测试-歌手');
    expect(artist.sourceId, 'netease');
    expect(artist.coverUrl, 'https://cover.example/r1.jpg');
    expect(artist.seedTrack?.remoteId, 'r1');
    expect(artist.sourceRef.query, '测试 歌手');
    expect(artist.sourceRef.hasQuery, isTrue);
    expect(artist.loaded, isFalse);

    final album = MusicPlaylist.album('测试专辑', seedTrack: _localTrack);
    expect(album.kind, PlaylistKind.album);
    expect(album.sourceRef.album, isTrue);
    expect(album.sourceRef.query, '测试专辑');
    expect(album.coverUrl, isEmpty);

    final search = MusicPlaylist.search(
      '周杰伦',
      sourceIds: const ['netease', 'qq'],
      tracks: const [_localTrack],
    );
    expect(search.kind, PlaylistKind.search);
    expect(search.loaded, isTrue);
    expect(search.effectiveTrackCount, 1);
    expect(search.sourceRef.sourceIds, ['netease', 'qq']);
  });

  test('copyWith and source ref JSON round-trip preserve values', () {
    final playlist = MusicPlaylist.artist('歌手')
        .copyWith(tracks: const [_remoteTrack], loaded: true, title: '新标题');
    expect(playlist.title, '新标题');
    expect(playlist.tracks.single.remoteId, 'r1');
    expect(playlist.loaded, isTrue);
    expect(playlist.capabilities.canDownload, isTrue);

    const ref = PlaylistSourceRef(
      sourceId: 'qq',
      collectionId: 'p1',
      query: 'q',
      album: true,
      sourceIds: ['qq', 'netease'],
    );
    final restored = PlaylistSourceRef.fromJson(ref.toJson());
    expect(restored.sourceId, 'qq');
    expect(restored.collectionId, 'p1');
    expect(restored.query, 'q');
    expect(restored.album, isTrue);
    expect(restored.sourceIds, ['qq', 'netease']);
  });
}
