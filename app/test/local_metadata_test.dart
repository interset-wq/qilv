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
}
