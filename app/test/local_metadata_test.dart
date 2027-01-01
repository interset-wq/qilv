import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/local_metadata.dart';

void main() {
  test('cleanMetadataValue strips site suffixes and placeholders', () {
    expect(cleanMetadataValue('我知道[music.migu.cn]'), '我知道');
    expect(cleanMetadataValue('By2 [www.example.com]'), 'By2');
    expect(cleanMetadataValue('Need U (music.migu.cn)'), 'Need U');
    expect(cleanMetadataValue('<unknown>'), '');
    expect(cleanMetadataValue('localmusic'), '');
    expect(cleanMetadataValue('未知专辑'), '');
    expect(cleanMetadataValue('发如雪 (Live)'), '发如雪 (Live)');
  });

  test('metadataSearchQuery combines title and clean artist', () {
    expect(
      metadataSearchQuery(title: '我知道[music.migu.cn]', artist: '<unknown>'),
      '我知道',
    );
    expect(metadataSearchQuery(title: '发如雪', artist: '周杰伦'), '发如雪 周杰伦');
    expect(metadataSearchQuery(title: '周杰伦 发如雪', artist: '周杰伦'), '周杰伦 发如雪');
  });

  test('metadataFilenameStem cleans paths, tags, and track numbers', () {
    expect(metadataFilenameStem('01 - 周杰伦 - 晴天.mp3'), '周杰伦 - 晴天');
    expect(
      metadataFilenameStem('/music/By2 - 我知道[music.migu.cn].flac'),
      'By2 - 我知道',
    );
    expect(
      metadataFilenameStem(
        'content://media/external/audio/media/primary%3AMusic%2F晴天.mp3',
      ),
      '晴天',
    );
  });

  test('filenameMetadataCandidates offers both naming orders', () {
    final spaced = filenameMetadataCandidates('周杰伦 - 晴天.mp3');
    expect(spaced.length, 2);
    expect(spaced[0].artistFirst, isTrue);
    expect(spaced[0].title, '晴天');
    expect(spaced[0].artist, '周杰伦');
    expect(spaced[1].artistFirst, isFalse);
    expect(spaced[1].title, '周杰伦');
    expect(spaced[1].artist, '晴天');

    final compact = filenameMetadataCandidates('晴天-周杰伦.flac');
    expect(compact.length, 2);
    expect(compact[1].title, '晴天');
    expect(compact[1].artist, '周杰伦');

    final numbered = filenameMetadataCandidates('01. 歌手 - 歌曲.mp3');
    expect(numbered.first.title, '歌曲');
    expect(numbered.first.artist, '歌手');

    expect(filenameMetadataCandidates('Spider-Man.mp3'), isEmpty);
    expect(filenameMetadataCandidates('只有歌名.mp3'), isEmpty);
  });
}
