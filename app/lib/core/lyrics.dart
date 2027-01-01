class LyricWord {
  const LyricWord({required this.start, this.end, required this.text});

  final Duration start;
  final Duration? end;
  final String text;

  LyricWord shifted(Duration delta) => LyricWord(
    start: _shiftTime(start, delta),
    end: end == null ? null : _shiftTime(end!, delta),
    text: text,
  );
}

class LyricLine {
  const LyricLine({
    required this.time,
    required this.text,
    this.translation = '',
    this.romanization = '',
    this.words = const [],
    this.end,
  });

  final Duration time;
  final String text;
  final String translation;
  final String romanization;
  final List<LyricWord> words;
  final Duration? end;

  bool get hasExtras => translation.isNotEmpty || romanization.isNotEmpty;
  bool get hasWordTimings => words.length > 1;

  LyricLine withExtra(String value) {
    if (value.isEmpty || value == text) return this;
    final originalIsLatin = _looksLatin(text);
    final extraIsLatin = _looksLatin(value);
    if (romanization.isEmpty &&
        extraIsLatin &&
        !originalIsLatin &&
        !_looksLikeTranslation(value)) {
      return _copy(romanization: value);
    }
    if (translation.isEmpty) {
      return _copy(translation: value);
    }
    if (romanization.isEmpty) {
      return _copy(romanization: value);
    }
    return this;
  }

  LyricLine shifted(Duration delta) => LyricLine(
    time: _shiftTime(time, delta),
    text: text,
    translation: translation,
    romanization: romanization,
    words: [for (final word in words) word.shifted(delta)],
    end: end == null ? null : _shiftTime(end!, delta),
  );

  LyricLine _copy({
    String? translation,
    String? romanization,
    List<LyricWord>? words,
  }) => LyricLine(
    time: time,
    text: text,
    translation: translation ?? this.translation,
    romanization: romanization ?? this.romanization,
    words: words ?? this.words,
    end: end,
  );
}

Duration _shiftTime(Duration time, Duration delta) {
  final shifted = time + delta;
  return shifted.isNegative ? Duration.zero : shifted;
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
  bool get hasWordTimings => lines.any((line) => line.hasWordTimings);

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
final _inlineBoundary = RegExp(
  r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]|'
  r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>',
);
final _inlineIndexTag = RegExp(r'<\d+,\d+(?:,\d+)?>');
final _qrcWordTag = RegExp(r'\(\d+,\d+(?:,\d+)?\)');
final _metadataTag = RegExp(r'^\[([a-zA-Z]+):(.*)\]$');
final _offsetTag = RegExp(
  r'^\[offset:\s*([+-]?\d+)\s*\]$',
  caseSensitive: false,
);
final _wordTag = RegExp(r'<(\d+),(\d+)(?:,\d+)?>|\((\d+),(\d+)(?:,\d+)?\)');
final _textBeforeQrcTag = RegExp(r'([^()<]*?)\((\d+),(\d+)(?:,\d+)?\)');

class _ParsedLineContent {
  const _ParsedLineContent({required this.text, required this.words});

  final String text;
  final List<LyricWord> words;
}

class _IndexedLine {
  const _IndexedLine(this.index, this.line);

  final int index;
  final LyricLine line;
}

int _lrcTagMs(Match tag) {
  final minutes = int.tryParse(tag.group(1) ?? '') ?? 0;
  final seconds = int.tryParse(tag.group(2) ?? '') ?? 0;
  final fractionRaw = tag.group(3) ?? '';
  var millis = 0;
  if (fractionRaw.isNotEmpty) {
    final digits = fractionRaw.padRight(3, '0').substring(0, 3);
    millis = int.tryParse(digits) ?? 0;
  }
  return minutes * 60000 + seconds * 1000 + millis;
}

int _boundaryMs(Match match) {
  if (match.group(1) != null) return _lrcTagMs(match);
  final minutes = int.tryParse(match.group(4) ?? '') ?? 0;
  final seconds = int.tryParse(match.group(5) ?? '') ?? 0;
  final fractionRaw = match.group(6) ?? '';
  var millis = 0;
  if (fractionRaw.isNotEmpty) {
    final digits = fractionRaw.padRight(3, '0').substring(0, 3);
    millis = int.tryParse(digits) ?? 0;
  }
  return minutes * 60000 + seconds * 1000 + millis;
}

String _cleanWordText(String raw) => raw
    .replaceAll(_inlineIndexTag, '')
    .replaceAll(_qrcWordTag, '')
    .replaceAll(RegExp(r'\[\d+,\d+\]'), '');

Duration _ms(int value) => Duration(milliseconds: value < 0 ? 0 : value);

_ParsedLineContent _parseInlineLrc(String content, int lineStartMs) {
  final matches = _inlineBoundary.allMatches(content).toList();
  if (matches.isEmpty) {
    final text = _cleanWordText(content).trim();
    return _ParsedLineContent(text: text, words: const []);
  }
  final words = <LyricWord>[];
  var cursor = 0;
  var segmentStart = lineStartMs;
  for (final match in matches) {
    final raw = _cleanWordText(content.substring(cursor, match.start));
    final endMs = _boundaryMs(match);
    if (raw.isNotEmpty) {
      words.add(
        LyricWord(start: _ms(segmentStart), end: _ms(endMs), text: raw),
      );
    }
    segmentStart = endMs;
    cursor = match.end;
  }
  final tail = _cleanWordText(content.substring(cursor));
  if (tail.isNotEmpty) {
    words.add(LyricWord(start: _ms(segmentStart), text: tail));
  }
  final text = words.map((word) => word.text).join().trim();
  if (text.isEmpty) return const _ParsedLineContent(text: '', words: []);
  return _ParsedLineContent(text: text, words: words);
}

_ParsedLineContent _parseKrcQrcContent(String content, int lineStartMs) {
  final trimmed = content.trimLeft();
  final startsWithTag = trimmed.startsWith('<') || trimmed.startsWith('(');
  if (startsWithTag) {
    final matches = _wordTag.allMatches(content).toList();
    if (matches.isEmpty) return const _ParsedLineContent(text: '', words: []);
    final words = <LyricWord>[];
    for (var i = 0; i < matches.length; i++) {
      final match = matches[i];
      final isKrc = match.group(1) != null;
      final rawStart = int.tryParse(match.group(isKrc ? 1 : 3) ?? '') ?? 0;
      final rawDuration = int.tryParse(match.group(isKrc ? 2 : 4) ?? '') ?? 0;
      final startMs = isKrc ? lineStartMs + rawStart : rawStart;
      final textRaw = content.substring(
        match.end,
        i + 1 < matches.length ? matches[i + 1].start : content.length,
      );
      final text = _cleanWordText(textRaw);
      if (text.trim().isEmpty) continue;
      words.add(
        LyricWord(
          start: _ms(startMs),
          end: _ms(startMs + rawDuration),
          text: text,
        ),
      );
    }
    final text = words.map((word) => word.text).join().trim();
    if (text.isEmpty) return const _ParsedLineContent(text: '', words: []);
    return _ParsedLineContent(text: text, words: words);
  }
  final sanitized = content.replaceAll(RegExp(r'\[\d+,\d+\]'), '');
  final matches = _textBeforeQrcTag.allMatches(sanitized).toList();
  if (matches.isEmpty) {
    final text = _cleanWordText(sanitized).trim();
    return _ParsedLineContent(text: text, words: const []);
  }
  final words = <LyricWord>[];
  for (final match in matches) {
    final raw = match.group(1) ?? '';
    final startMs = int.tryParse(match.group(2) ?? '') ?? 0;
    final durationMs = int.tryParse(match.group(3) ?? '') ?? 0;
    if (raw.trim().isEmpty) continue;
    words.add(
      LyricWord(start: _ms(startMs), end: _ms(startMs + durationMs), text: raw),
    );
  }
  final text = words.map((word) => word.text).join().trim();
  if (text.isEmpty) return const _ParsedLineContent(text: '', words: []);
  return _ParsedLineContent(text: text, words: words);
}

ParsedLyrics parseLyrics(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final rawLines = normalized.split('\n');
  var metadataOffsetMs = 0;
  for (final rawLine in rawLines) {
    final line = rawLine.trim();
    final offset = _offsetTag.firstMatch(line);
    if (offset != null) {
      metadataOffsetMs = int.tryParse(offset.group(1) ?? '') ?? 0;
    }
  }

  final result = <LyricLine>[];
  final untimedLines = <String>[];
  for (final rawLine in rawLines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (_metadataTag.hasMatch(line)) continue;

    if (_lrcTag.hasMatch(line)) {
      // Standard LRC puts one or more line timestamps at the start. Karaoke
      // style LRC repeats timestamps before every word/character inside the
      // line, while music-lib verbatim LRC also emits timestamps after words.
      // Leading timestamps are line markers only when no inline timing follows;
      // otherwise the extra ones are word boundaries.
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
      final afterLeading = line.substring(cursor);
      final hasInline = _inlineBoundary.hasMatch(afterLeading);
      final content = hasInline && leading.length > 1
          ? line.substring(leading.first.end)
          : afterLeading;
      final lineTags = hasInline || leading.length == 1
          ? [leading.first]
          : leading;
      final startMs = _lrcTagMs(leading.first);
      final parsedContent = _parseInlineLrc(content, startMs);
      if (parsedContent.text.isEmpty) continue;
      for (final tag in lineTags) {
        final tagMs = _lrcTagMs(tag);
        final lineStart = _ms(tagMs);
        final lineWords = parsedContent.words.isEmpty
            ? const <LyricWord>[]
            : [
                for (final word in parsedContent.words)
                  LyricWord(
                    start: lineStart + word.start - _ms(startMs),
                    end: word.end == null
                        ? null
                        : lineStart + word.end! - _ms(startMs),
                    text: word.text,
                  ),
              ];
        result.add(
          LyricLine(
            time: lineStart,
            text: parsedContent.text,
            words: lineWords,
          ),
        );
      }
      continue;
    }

    final krc = _krcQrcTag.firstMatch(line);
    if (krc != null) {
      final startMs = int.tryParse(krc.group(1) ?? '') ?? 0;
      final durationMs = int.tryParse(krc.group(2) ?? '') ?? 0;
      final parsedContent = _parseKrcQrcContent(
        line.substring(krc.end),
        startMs,
      );
      if (parsedContent.text.isEmpty) continue;
      result.add(
        LyricLine(
          time: _ms(startMs),
          text: parsedContent.text,
          words: parsedContent.words,
          end: durationMs > 0 ? _ms(startMs + durationMs) : null,
        ),
      );
      continue;
    }

    untimedLines.add(line);
  }

  // Dart's sort is not guaranteed stable; sort with original indices so the
  // provider's original/romanization/translation order is preserved.
  final indexed = <_IndexedLine>[];
  for (var i = 0; i < result.length; i++) {
    indexed.add(_IndexedLine(i, result[i]));
  }
  indexed.sort((a, b) {
    final byTime = a.line.time.compareTo(b.line.time);
    return byTime != 0 ? byTime : a.index.compareTo(b.index);
  });

  var grouped = <LyricLine>[];
  for (final item in indexed) {
    final line = item.line;
    if (grouped.isNotEmpty && grouped.last.time == line.time) {
      grouped[grouped.length - 1] = grouped.last.withExtra(line.text);
    } else {
      grouped.add(line);
    }
  }

  if (metadataOffsetMs != 0) {
    final delta = Duration(milliseconds: -metadataOffsetMs);
    grouped = [for (final line in grouped) line.shifted(delta)];
  }

  for (var i = 0; i < grouped.length; i++) {
    final line = grouped[i];
    if (line.words.isEmpty) continue;
    final words = <LyricWord>[];
    for (var j = 0; j < line.words.length; j++) {
      final word = line.words[j];
      if (word.end != null &&
          !word.end!.isNegative &&
          word.end! >= word.start) {
        words.add(word);
        continue;
      }
      Duration inferred;
      if (j + 1 < line.words.length) {
        inferred = line.words[j + 1].start;
      } else if (i + 1 < grouped.length && grouped[i + 1].time > word.start) {
        inferred = grouped[i + 1].time;
      } else {
        inferred = word.start + const Duration(seconds: 2);
      }
      if (inferred <= word.start) {
        inferred = word.start + const Duration(milliseconds: 200);
      }
      words.add(LyricWord(start: word.start, end: inferred, text: word.text));
    }
    grouped[i] = LyricLine(
      time: line.time,
      text: line.text,
      translation: line.translation,
      romanization: line.romanization,
      words: words,
      end: line.end,
    );
  }

  final plain = grouped.isNotEmpty
      ? grouped.map((line) => line.text).join('\n').trim()
      : untimedLines.join('\n').trim();
  return ParsedLyrics(lines: grouped, plain: plain);
}
