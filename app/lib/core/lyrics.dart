class LyricLine {
  const LyricLine({required this.time, required this.text});

  final Duration time;
  final String text;
}

class ParsedLyrics {
  const ParsedLyrics({required this.lines, required this.plain});

  final List<LyricLine> lines;
  final String plain;

  bool get isTimed => lines.isNotEmpty;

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
final _qrcWordTag = RegExp(r'\(\d+,\d+(?:,\d+)?\)');
final _metadataTag = RegExp(r'^\[[a-zA-Z]+:.*\]$');

ParsedLyrics parseLyrics(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final result = <LyricLine>[];

  for (final rawLine in normalized.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || _metadataTag.hasMatch(line)) continue;

    final tags = _lrcTag.allMatches(line).toList();
    if (tags.isNotEmpty) {
      var text = line.substring(tags.last.end).trim();
      text = text.replaceAll(_inlineWordTag, '').trim();
      if (text.isEmpty) continue;
      for (final tag in tags) {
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
  return ParsedLyrics(lines: result, plain: normalized.trim());
}
