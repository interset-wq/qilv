import 'package:flutter_test/flutter_test.dart';

import 'package:qilv/core/lyrics.dart';

void main() {
  test('parses standard LRC timestamps, metadata, and inline word tags', () {
    const raw = '''
[ti:Song]
[ar:Artist]
[00:01.00]First <00:01.20>line
[00:02.50][00:05.00]Chorus line
[00:03.125]Third line
''';
    final parsed = parseLyrics(raw);
    expect(parsed.isTimed, isTrue);
    expect(parsed.lines.length, 4);
    expect(parsed.lines.first.time, const Duration(seconds: 1));
    expect(parsed.lines.first.text, 'First line');
    expect(parsed.lines[1].time, const Duration(seconds: 2, milliseconds: 500));
    expect(parsed.lines[2].time, const Duration(seconds: 3, milliseconds: 125));
    expect(parsed.lines[3].time, const Duration(seconds: 5));
  });

  test('parses QRC/YRC/KRC style millisecond tags and strips word markup', () {
    const raw = '''
[0,1200](120,200,0)Hello (400,200,0)world
[1500,900](1500,300,0)Second (1800,300,0)line
''';
    final parsed = parseLyrics(raw);
    expect(parsed.isTimed, isTrue);
    expect(parsed.lines.length, 2);
    expect(parsed.lines.first.time, Duration.zero);
    expect(parsed.lines.first.text, 'Hello world');
    expect(parsed.lines[1].time, const Duration(milliseconds: 1500));
    expect(parsed.lines[1].text, 'Second line');
  });

  test('falls back to plain text and computes the active line', () {
    final plain = parseLyrics('Just plain lyrics');
    expect(plain.isTimed, isFalse);
    expect(plain.plain, 'Just plain lyrics');

    final parsed = parseLyrics(
      '[00:10.00]Ten\n[00:20.00]Twenty\n[00:30.00]Thirty',
    );
    expect(parsed.activeIndexAt(const Duration(seconds: 5)), 0);
    expect(parsed.activeIndexAt(const Duration(seconds: 20)), 1);
    expect(parsed.activeIndexAt(const Duration(seconds: 35)), 2);
  });
}
