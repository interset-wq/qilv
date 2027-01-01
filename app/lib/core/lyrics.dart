class LyricLine {
  const LyricLine({
    required this.time,
    required this.text,
    this.translation = '',
    this.romanization = '',
  });

  final Duration time;
  final String text;
  final String translation;
  final String romanization;

  bool get hasExtras => translation.isNotEmpty || romanization.isNotEmpty;

  LyricLine withExtra(String value) {
    if (value.isEmpty) return this;
    final originalIsLatin = _looksLatin(text);
    final extraIsLatin = _looksLatin(value);
    if (romanization.isEmpty &&
        extraIsLatin &&
        !originalIsLatin &&
        !_looksLikeTranslation(value)) {
      return LyricLine(
        time: time,
        text: text,
        translation: translation,
        romanization: value,
      );
    }
    if (translation.isEmpty) {
      return LyricLine(
        time: time,
        text: text,
        translation: value,
        romanization: romanization,
      );
    }
    if (romanization.isEmpty) {
      return LyricLine(
        time: time,
        text: text,
        translation: translation,
        romanization: value,
      );
    }
    return this;
  }
}

bool _looksLikeTranslation(String value) {
  const markers = {
    'the',
    'and',
    'of',
    'is',
    'are',
    'you',
    'your',
    'my',
    'we',
    'with',
    'for',
    'that',
    'this',
    'was',
    'were',
    'have',
    'has',
    'hear',
    'voice',
  };
  final words = value
      .toLowerCase()
      .split(RegExp(r'[^a-z]+'))
      .where((word) => word.isNotEmpty);
  return words.any(markers.contains);
}

bool _looksLatin(String value) {
  var latin = 0;
  var cjk = 0;
  for (final rune in value.runes) {
    if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3040 && rune <= 0x30FF) ||
        (rune >= 0xAC00 && rune <= 0xD7AF)) {
      cjk++;
    } else if ((rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A)) {
      latin++;
    }
  }
  return latin > 0 && cjk == 0;
}

class ParsedLyrics {
  const ParsedLyrics({required this.lines, required this.plain});

  final List<LyricLine> lines;
  final String plain;

  bool get isTimed => lines.isNotEmpty;
  bool get hasTranslation => lines.any((line) => line.translation.isNotEmpty);
  bool get hasRomanization => lines.any((line) => line.romanization.isNotEmpty);

  /// Index of the line active at [position], or -1 before the first line.
  int activeIndexAt(Duration position) {
    if (lines.isEmpty) return -1;
    var index = 0;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time <= position) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }
}

final _lrcTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final _krcQrcTag = RegExp(r'^\[(\d+),(\d+)\]');
final _inlineWordTag = RegExp(r'<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>');
final _inlineIndexTag = RegExp(r'<\d+,\d+(?:,\d+)?>');
final _qrcWordTag = RegExp(r'\(\d+,\d+(?:,\d+)?\)');
final _metadataTag = RegExp(r'^\[[a-zA-Z]+:.*\]$');

ParsedLyrics parseLyrics(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final result = <LyricLine>[];
  final plainLines = <String>[];

  for (final rawLine in normalized.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (_metadataTag.hasMatch(line)) continue;
    plainLines.add(line);

    if (_lrcTag.hasMatch(line)) {
      // Standard LRC puts one or more line timestamps at the start. Karaoke
      // style LRC (common on QQ/Kugou) repeats a timestamp before each word or
      // character inside the line; those inline timestamps belong to the same
      // line and must not discard the lyric text.
      final leading = <Match>[];
      var cursor = 0;
      while (cursor < line.length) {
        while (cursor < line.length && line.codeUnitAt(cursor) <= 0x20) {
          cursor++;
        }
        final match = _lrcTag.matchAsPrefix(line, cursor);
        if (match == null) break;
        leading.add(match);
        cursor = match.end;
      }
      if (leading.isEmpty) continue;
      final text = line
          .replaceAll(_lrcTag, '')
          .replaceAll(_inlineWordTag, '')
          .replaceAll(_inlineIndexTag, '')
          .trim();
      if (text.isEmpty) continue;
      for (final tag in leading) {
        final minutes = int.tryParse(tag.group(1) ?? '') ?? 0;
        final seconds = int.tryParse(tag.group(2) ?? '') ?? 0;
        final fractionRaw = tag.group(3) ?? '';
        var millis = 0;
        if (fractionRaw.isNotEmpty) {
          final digits = fractionRaw.padRight(3, '0').substring(0, 3);
          millis = int.tryParse(digits) ?? 0;
        }
        result.add(
          LyricLine(
            time: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: millis,
            ),
            text: text,
          ),
        );
      }
      continue;
    }

    final krc = _krcQrcTag.firstMatch(line);
    if (krc != null) {
      final startMs = int.tryParse(krc.group(1) ?? '') ?? 0;
      var text = line.substring(krc.end).trim();
      text = text
          .replaceAll(_qrcWordTag, '')
          .replaceAll(_inlineWordTag, '')
          .replaceAll(_inlineIndexTag, '')
          .trim();
      if (text.isEmpty) continue;
      result.add(
        LyricLine(
          time: Duration(milliseconds: startMs),
          text: text,
        ),
      );
    }
  }

  result.sort((a, b) => a.time.compareTo(b.time));
  final grouped = <LyricLine>[];
  for (final line in result) {
    if (grouped.isNotEmpty && grouped.last.time == line.time) {
      grouped[grouped.length - 1] = grouped.last.withExtra(line.text);
    } else {
      grouped.add(line);
    }
  }
  return ParsedLyrics(lines: grouped, plain: plainLines.join('\n').trim());
}
