import 'package:flutter_test/flutter_test.dart';

import 'package:qilv/core/lyrics.dart';

void main() {
  test(
    'parses word timings from verbatim music-lib LRC and keeps translations',
    () {
      const raw = '''
[ti:Test]
[00:01.00]Hel[00:01.25]lo [00:01.60]world[00:02.00]
[00:01.00]你好世界
''';
      final parsed = parseLyrics(raw);
      expect(parsed.isTimed, isTrue);
      expect(parsed.hasWordTimings, isTrue);
      expect(parsed.lines, hasLength(1));
      final line = parsed.lines.first;
      expect(line.text, 'Hello world');
      expect(line.translation, '你好世界');
      expect(line.words, hasLength(3));
      expect(line.words[0].text, 'Hel');
      expect(line.words[0].start, const Duration(seconds: 1));
      expect(line.words[0].end, const Duration(seconds: 1, milliseconds: 250));
      expect(line.words[1].text, 'lo ');
      expect(line.words[2].text, 'world');
      expect(line.words[2].end, const Duration(seconds: 2));
    },
  );

  test('parses enhanced LRC angle word timestamps', () {
    const raw =
        '[00:10.00]<00:10.00>First <00:10.50>second <00:11.00>line<00:11.50>';
    final parsed = parseLyrics(raw);
    final line = parsed.lines.single;
    expect(line.text, 'First second line');
    expect(line.hasWordTimings, isTrue);
    expect(line.words.first.start, const Duration(seconds: 10));
    expect(line.words.last.end, const Duration(seconds: 11, milliseconds: 500));
  });

  test('applies LRC offset metadata to lines and word timings', () {
    final parsed = parseLyrics(
      '[offset:500]\n[00:02.00]A[00:02.50]B[00:03.00]',
    );
    final line = parsed.lines.single;
    expect(line.time, const Duration(milliseconds: 1500));
    expect(line.words.first.start, const Duration(milliseconds: 1500));
    expect(line.words.last.end, const Duration(milliseconds: 2500));
  });

  test('repeated line timestamps remain separate lines without extras', () {
    final parsed = parseLyrics('[00:01.00][00:03.00]Chorus line');
    expect(parsed.lines, hasLength(2));
    expect(parsed.lines[0].time, const Duration(seconds: 1));
    expect(parsed.lines[1].time, const Duration(seconds: 3));
    expect(parsed.lines[0].hasExtras, isFalse);
    expect(parsed.lines[1].hasExtras, isFalse);
    expect(parsed.lines[0].text, 'Chorus line');
    expect(parsed.lines[1].text, 'Chorus line');
  });

  test('raw KRC/QRC word tags carry per-word timings', () {
    const raw = '''
[1500,900](1500,300,0)Second (1800,300,0)line
''';
    final parsed = parseLyrics(raw);
    final line = parsed.lines.single;
    expect(line.text, 'Second line');
    expect(line.hasWordTimings, isTrue);
    expect(line.words.first.start, const Duration(milliseconds: 1500));
    expect(line.words.first.end, const Duration(milliseconds: 1800));
    expect(line.words.last.end, const Duration(milliseconds: 2100));
  });
}
