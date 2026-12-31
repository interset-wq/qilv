import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Decorative vinyl groove art from the QILV design language.
class GrooveArt extends StatelessWidget {
  const GrooveArt({super.key, this.size = 220});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1D3137).withValues(alpha: .22),
              blurRadius: size * 0.15,
              offset: Offset(0, size * 0.08),
            ),
          ],
        ),
        child: CustomPaint(painter: _GroovePainter()),
      ),
    );
  }
}

class _GroovePainter extends CustomPainter {
  static const _discDark = Color(0xFF172631);
  static const _discLight = Color(0xFF263C43);
  static const _discMid = Color(0xFF1D3139);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final discPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_discMid, Color(0xFF192A35), Color(0xFF101D26)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, discPaint);

    final ringPaint = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 15; i++) {
      final fraction = 0.20 + i * 0.052;
      ringPaint
        ..color = i.isEven
            ? _discLight.withValues(alpha: .75)
            : _discDark.withValues(alpha: .85)
        ..strokeWidth = radius * 0.026;
      canvas.drawCircle(center, radius * fraction, ringPaint);
    }

    // Subtle sheen across the upper-left side of the record.
    final sheenPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.035
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: .07);
    canvas.drawArc(
      rect.deflate(radius * 0.19),
      math.pi * 1.10,
      math.pi * 0.34,
      false,
      sheenPaint,
    );

    final labelRadius = radius * 0.30;
    canvas.drawCircle(
      center,
      labelRadius,
      Paint()..color = const Color(0xFFF2B66D),
    );
    canvas.drawCircle(
      center,
      labelRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.032
        ..color = Colors.white.withValues(alpha: .16),
    );
    canvas.drawCircle(
      center,
      radius * 0.032,
      Paint()..color = const Color(0xFFF8F7EE),
    );

    // Amber glint near the top-right edge, echoing the design's record-glint.
    final glintPaint = Paint()
      ..color = const Color(0xFFF2B66D).withValues(alpha: .7)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final glintStart = Offset(
      center.dx + radius * 0.48,
      center.dy - radius * 0.78,
    );
    final glintEnd = Offset(
      center.dx + radius * 0.62,
      center.dy - radius * 0.68,
    );
    canvas.drawLine(glintStart, glintEnd, glintPaint);
  }

  @override
  bool shouldRepaint(covariant _GroovePainter oldDelegate) => false;
}

class _CoverPalette {
  const _CoverPalette(this.start, this.end);

  final Color start;
  final Color end;
}

const _coverPalettes = <_CoverPalette>[
  _CoverPalette(Color(0xFF627D78), Color(0xFF253940)),
  _CoverPalette(Color(0xFF8A7383), Color(0xFF344353)),
  _CoverPalette(Color(0xFF7D8F85), Color(0xFF33424B)),
  _CoverPalette(Color(0xFF62738C), Color(0xFF293846)),
  _CoverPalette(Color(0xFF647B7A), Color(0xFF283C44)),
];

int _paletteIndex(Object seed) {
  if (seed is int) return seed.abs() % _coverPalettes.length;
  var hash = 0;
  for (final unit in seed.toString().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash % _coverPalettes.length;
}

/// Deterministic gradient placeholder cover built around the QILV brand mark.
class QilvCoverTile extends StatelessWidget {
  const QilvCoverTile({
    super.key,
    required this.seed,
    this.size = 38,
    this.width,
    this.radius,
  });

  final Object seed;
  final double size;
  final double? width;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final palette = _coverPalettes[_paletteIndex(seed)];
    final cornerRadius = radius ?? size * 0.25;
    final markSize = size * 0.56;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(cornerRadius),
        child: SizedBox(
          width: width ?? size,
          height: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [palette.start, palette.end],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: markSize,
                  height: markSize,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(markSize * 0.22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .20),
                        blurRadius: size * 0.08,
                        offset: Offset(0, size * 0.03),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(markSize * 0.22),
                    child: SvgPicture.asset(
                      'assets/brand/qilv-mark.svg',
                      width: markSize,
                      height: markSize,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular artist avatar showing the first character of the artist name.
class QilvArtistAvatar extends StatelessWidget {
  const QilvArtistAvatar({super.key, required this.name, this.size = 52});

  final String name;
  final double size;

  String get _initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return String.fromCharCode(trimmed.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final palette = _coverPalettes[_paletteIndex(name.trim())];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.start, palette.end],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: .22),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .30),
              blurRadius: size * 0.20,
              offset: Offset(0, size * 0.10),
            ),
          ],
        ),
        child: Text(
          _initial,
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.42,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Static equalizer bars used as a lightweight "now playing" accent.
class QilvWaveBars extends StatelessWidget {
  const QilvWaveBars({super.key, this.bars = 9, this.height = 22});

  final int bars;
  final double height;

  @override
  Widget build(BuildContext context) {
    final color = QilvColors.jade.withValues(alpha: .62);
    const pattern = [0.4, 0.78, 0.58, 0.9, 0.5, 1.0, 0.66, 0.42, 0.84];
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < bars; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Container(
                width: 3,
                height: height * pattern[i % pattern.length],
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
