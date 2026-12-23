import 'dart:math' as math;
import 'dart:ui' show clampDouble;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// The picture of the last step: four lines leave the ring, and each of them
/// ends in the wave of a style, beside its name and its key.
class OnboardingRoutes extends StatelessWidget {
  /// Creates the lines.
  const OnboardingRoutes({required this.isGrowing, super.key});

  /// Whether they grow out of the ring, one after another. Otherwise they are
  /// there at once.
  final bool isGrowing;

  /// The whole movement in milliseconds.
  static const int _length = 1240;

  /// Every line comes a bit later than the one above it.
  static const int _step = 50;

  static double _shareAt(double clock, int start, int time, Curve curve) =>
      curve.transform(clampDouble((clock - start) / time, 0, 1));

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(
        begin: isGrowing ? 0 : _length.toDouble(),
        end: _length.toDouble(),
      ),
      duration: AppMotion.of(context, const Duration(milliseconds: _length)),
      builder: (context, clock, _) => Stack(
        children: [
          for (final (i, tone) in CorrectionVariantKind.values.indexed) ...[
            Positioned.fill(
              child: CustomPaint(
                painter: _LinePainter(
                  line: _lines[i],
                  share: _shareAt(
                    clock,
                    300 + _step * i,
                    700,
                    const Cubic(0.4, 0, 0.3, 1),
                  ),
                  color: palette.ofTone(tone).line,
                ),
              ),
            ),
            Positioned.fill(
              top: _stops[i],
              child: _LineEnd(
                tone: tone,
                number: i + 1,
                opacity: _shareAt(clock, 850 + _step * i, 200, Curves.ease),
                growth: _shareAt(clock, 850 + _step * i, 240, AppMotion.curve),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// How low the lines end, on a sheet with the ring at half of its height.
const List<double> _stops = [112, 284, 456, 628];
const double _ringHeight = 360;
const double _stroke = 24;

final List<Path> _lines = [
  for (var i = 0; i < _stops.length; i++)
    _lineTo(CorrectionVariantKind.values[i], i),
];

/// Out of the ring, across at an angle of 60° and on into the wave, like a
/// line on the map of a city railway.
Path _lineTo(CorrectionVariantKind tone, int index) {
  const x = 312.0;
  final y = _stops[index];
  final startY = _ringHeight + (index - 1.5) * 34;
  // Starts below the ring, which is drawn above the lines.
  final startX =
      math.sqrt(math.pow(153, 2) - math.pow(startY - _ringHeight, 2)) - 14;
  final up = (y - startY).sign;
  final bendX = x - 24 - (y - startY).abs() * 0.577;
  return Path()
    ..moveTo(startX, startY)
    ..lineTo(bendX - 24, startY)
    ..quadraticBezierTo(bendX, startY, bendX + 12, startY + up * 21)
    ..lineTo(x - 36, y - up * 21)
    ..quadraticBezierTo(x - 24, y, x, y)
    ..extendWithPath(_waveOf(tone), Offset(x - 12, y));
}

/// The wave at the end of a line. It starts where the slope is smallest, so
/// that the line runs into it without an edge. Its first point has the height
/// zero.
Path _waveOf(CorrectionVariantKind tone) {
  final (phase, height) = switch (tone) {
    CorrectionVariantKind.balanced => (0.25, 72.0),
    CorrectionVariantKind.casual => (-2.739, 60.0),
    CorrectionVariantKind.formal => (0.0, 72.0),
    CorrectionVariantKind.concise => (0.1, 42.0),
  };
  return toneWavePath(
    tone,
    const Size(190, 84),
    pen: (stroke: _stroke, period: 82),
    phase: phase,
  ).shift(Offset(0, -height));
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.line, required this.share, required this.color});

  final Path line;

  /// How much of the line is drawn, from its start.
  final double share;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (share == 0) return;
    final whole = line.computeMetrics().single;
    canvas.drawPath(
      share == 1 ? line : whole.extractPath(0, whole.length * share),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) =>
      oldDelegate.share != share || oldDelegate.color != color;
}

/// The name of the style and its key at the end of a line. The top of this box
/// is where the line ends.
///
/// The words belong to the picture, so they keep their size.
class _LineEnd extends StatelessWidget {
  const _LineEnd({
    required this.tone,
    required this.number,
    required this.opacity,
    required this.growth,
  });

  final CorrectionVariantKind tone;
  final int number;
  final double opacity;

  /// How far the key has grown to its full size.
  final double growth;

  @override
  Widget build(BuildContext context) {
    final hue = AppPalette.of(context).ofTone(tone);
    final words = AppTextStyles.strongOf(context).copyWith(height: 1);
    return Opacity(
      opacity: opacity,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 300,
            top: 0,
            child: Baseline(
              baseline: 46,
              baselineType: TextBaseline.alphabetic,
              child: Text(
                AppLocalizations.of(context)!.correctionVariantLabel(tone),
                style: words.copyWith(fontSize: 19, color: hue.ink),
              ),
            ),
          ),
          Positioned(
            left: 512,
            top: -24,
            width: 68,
            height: 48,
            child: Transform.scale(
              scale: 0.7 + 0.3 * growth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: hue.solid,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Baseline(
                    baseline: 32,
                    baselineType: TextBaseline.alphabetic,
                    child: Text(
                      '⌥$number',
                      style: words.copyWith(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: hue.onSolid,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
