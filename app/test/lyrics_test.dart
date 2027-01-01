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

  test('groups music-lib original, romanization, and translation tracks', () {
    const raw = '''
[ti:潮汐之间]
[ar:林屿]
[00:01.00]潮汐之间
[00:01.00]Chao xi zhi jian
[00:01.00]Between the tides
[00:04.50]月光把远方留在这里
[00:04.50]Between the tides I hear my voice
''';
    final parsed = parseLyrics(raw);
    expect(parsed.isTimed, isTrue);
    expect(parsed.lines, hasLength(2));
    expect(parsed.lines.first.text, '潮汐之间');
    expect(parsed.lines.first.romanization, 'Chao xi zhi jian');
    expect(parsed.lines.first.translation, 'Between the tides');
    expect(parsed.hasRomanization, isTrue);
    expect(parsed.hasTranslation, isTrue);
    // Only translation provided: keep it in translation, not romanization.
    expect(parsed.lines[1].translation, 'Between the tides I hear my voice');
    expect(parsed.lines[1].romanization, isEmpty);
  });

  test('parses karaoke LRC with timestamps before every word', () {
    const raw = '''
[ti:我有一座蝴蝶花园]
[ar:张远]
[al:《十日终焉》齐夏角色印象曲]
[by:天琴实验室AI生成v1.0]

[00:00.00]我[00:00.12]有[00:00.25]一[00:00.37]座[00:00.50]蝴[00:00.63]蝶[00:00.75]花[00:00.88]园[00:01.00]-[00:01.13]张[00:01.26]远[00:01.38]
[00:01.51]“[00:01.62]十[00:01.73]日[00:01.83]终[00:01.94]焉[00:02.05]”[00:02.16]齐[00:02.27]夏[00:02.37]角[00:02.48]色[00:02.59]印[00:02.70]象[00:02.81]曲[00:02.91]
[00:06.06]<0,757,0>[00:06.81]
[00:07.57]作[00:07.69]词[00:07.80]: [00:07.92]唐[00:08.03]思[00:08.15]淼[00:08.27]
''';
    final parsed = parseLyrics(raw);
    expect(parsed.isTimed, isTrue);
    expect(parsed.lines, hasLength(3));
    expect(parsed.lines.first.time, Duration.zero);
    expect(parsed.lines.first.text, '我有一座蝴蝶花园-张远');
    expect(parsed.lines[1].time, const Duration(seconds: 1, milliseconds: 510));
    expect(parsed.lines[1].text, '“十日终焉”齐夏角色印象曲');
    expect(parsed.lines[2].text, '作词: 唐思淼');
    expect(parsed.lines.any((line) => line.text.contains('[00:')), isFalse);
    expect(
      parsed.lines.any((line) => line.text.contains('<0,757,0>')),
      isFalse,
    );
  });

  test('recognizes Chinese translation lines without mislabeling them', () {
    final parsed = parseLyrics(
      '[00:01.00]光の中へ\n[00:01.00]Hikari no naka e\n[00:01.00]走向光里',
    );
    expect(parsed.lines.first.text, '光の中へ');
    expect(parsed.lines.first.romanization, 'Hikari no naka e');
    expect(parsed.lines.first.translation, '走向光里');
  });
}
