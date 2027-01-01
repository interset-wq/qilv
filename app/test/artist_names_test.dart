import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/artist_names.dart';

void main() {
  test('splits common multi-artist delimiters across providers', () {
    expect(splitArtistNames('周杰伦 / 费玉清'), ['周杰伦', '费玉清']);
    expect(splitArtistNames('周杰伦、费玉清'), ['周杰伦', '费玉清']);
    expect(splitArtistNames('A & B, C；D'), ['A', 'B', 'C', 'D']);
    expect(splitArtistNames('A feat. B ft. C'), ['A', 'B', 'C']);
    expect(splitArtistNames('A featuring B with C'), ['A', 'B', 'C']);
    expect(splitArtistNames('A（feat. B）'), ['A', 'B']);
    expect(splitArtistNames('A x B × C'), ['A', 'B', 'C']);
    expect(splitArtistNames('A / A / B'), ['A', 'B']);
  });

  test('keeps empty and single-artist values usable', () {
    expect(splitArtistNames(''), isEmpty);
    expect(splitArtistNames('  '), isEmpty);
    expect(splitArtistNames('Solo Artist'), ['Solo Artist']);
    expect(splitArtistNames('Artist (Band)'), ['Artist Band']);
  });
}
