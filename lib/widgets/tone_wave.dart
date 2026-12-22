import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/widgets/settling_motion.dart';

/// Width of the line and length of one period of a wave.
typedef WavePen = ({double stroke, double period});

/// The pen that suits a wave of this [height].
WavePen wavePenFor(double height) => switch (height) {
  >= 26 => (stroke: math.min(6, 4 + (height - 26) / 7), period: 48),
  >= 18 => (stroke: 4, period: 21),
  _ => (stroke: 3, period: 14),
};

const double _turn = 2 * math.pi;

/// The line that stands for a style, in a box of the given [size].
///
/// [amplitude] scales its height, [phase] moves it by periods and [stretch]
/// widens them. At a stretch of 1 a whole number of periods fits, so the line
/// starts and ends in the middle.
Path toneWavePath(
  CorrectionVariantKind tone,
  Size size, {
  WavePen? pen,
  double amplitude = 1,
  double phase = 0,
  double stretch = 1,
}) {
  final (:stroke, :period) = pen ?? wavePenFor(size.height);
  final width = size.width - stroke;
  if (width <= 0) return Path();
  final step = width / math.max(1, (width / period).round()) * stretch;
  final line = (
    left: stroke / 2,
    middle: size.height / 2,
    width: width,
    height: math.max<double>(0, (size.height - stroke) / 2) * amplitude,
    step: step,
  );
  return switch (tone) {
    CorrectionVariantKind.balanced => _curve(
      line,
      period,
      phase,
      (x) => math.sin(_turn * x),
    ),
    CorrectionVariantKind.casual => _curve(line, period, phase, _loose),
    CorrectionVariantKind.formal => _steps(line, phase),
    CorrectionVariantKind.concise => _pulse(line, stroke, phase),
  };
}

typedef _Line = ({
  double left,
  double middle,
  double width,
  double height,
  double step,
});

/// A sine whose waves are never quite alike.
double _loose(double x) =>
    math.sin(_turn * (x + 0.13 * math.sin(_turn * x * 0.37))) *
    (0.68 + 0.32 * math.sin(_turn * x * 0.29 + 1));

Path _curve(
  _Line line,
  double period,
  double phase,
  double Function(double x) shape,
) {
  final path = Path();
  final gap = period / 32;
  final count = (line.width / gap).ceil();
  for (var i = 0; i <= count; i++) {
    final x = math.min(i * gap, line.width);
    final y = line.middle - line.height * shape(x / line.step - phase);
    if (i == 0) {
      path.moveTo(line.left + x, y);
    } else {
      path.lineTo(line.left + x, y);
    }
  }
  return path;
}

Path _steps(_Line line, double phase) {
  bool isLow(double x) => (x - phase + 0.25) % 1 < 0.5;
  double level(double x) =>
      line.middle + (isLow(x) ? line.height : -line.height);

  final path = Path()..moveTo(line.left, level(0));
  final periods = line.width / line.step;
  for (var i = (2 * (0.25 - phase) + 1e-6).ceil(); ; i++) {
    final x = i / 2 + phase - 0.25;
    if (x >= periods - 0.001) break;
    if (x <= 0) continue;
    path
      ..lineTo(line.left + x * line.step, level(x - 0.01))
      ..lineTo(line.left + x * line.step, level(x + 0.01));
  }
  return path..lineTo(line.left + line.width, level(periods - 0.002));
}

Path _pulse(_Line line, double stroke, double phase) {
  final right = line.left + line.width;
  final at = (0.5 + phase) % 1;
  final x = line.left + line.width * at;
  final reach = math.min(
    math.min((2 * line.height + stroke) * 0.46, stroke * 3.5),
    line.width / 5,
  );
  // The pulse grows in at one end and shrinks away at the other.
  final y = line.height * math.min(1, 3 * math.sin(math.pi * at));
  double inside(double value) => value.clamp(line.left, right);
  return Path()
    ..moveTo(line.left, line.middle)
    ..lineTo(inside(x - reach), line.middle)
    ..lineTo(inside(x - reach * 0.38), line.middle - y)
    ..lineTo(inside(x + reach * 0.38), line.middle + y)
    ..lineTo(inside(x + reach), line.middle)
    ..lineTo(right, line.middle);
}

/// The wave of a style, as long and as high as the room it is given.
class ToneWave extends StatefulWidget {
  /// Creates the wave of [tone].
  const ToneWave({
    required this.tone,
    required this.color,
    super.key,
    this.pen,
    this.amplitude = 1,
    this.isRunning = false,
  });

  /// The style.
  final CorrectionVariantKind tone;

  /// Colour of the line.
  final Color color;

  /// Width of the line and length of a period. By default they follow from the
  /// height.
  final WavePen? pen;

  /// Height of the wave, 1 fills the box.
  final double amplitude;

  /// Whether the wave travels.
  final bool isRunning;

  @override
  State<ToneWave> createState() => _ToneWaveState();
}

class _ToneWaveState extends State<ToneWave>
    with SingleTickerProviderStateMixin, SettlingMotion {
  late final _WaveMotion _motion = _WaveMotion(widget.tone)..settle(widget);

  @override
  void didUpdateWidget(ToneWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.tone = widget.tone;
    if (MediaQuery.disableAnimationsOf(context)) {
      stopMotion();
      _motion.settle(widget);
    } else if (!_motion.isSettled(widget)) {
      startMotion();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      stopMotion();
    } else if (widget.isRunning) {
      startMotion();
    }
  }

  @override
  bool advance(double seconds) => _motion.advance(widget, seconds);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _WavePainter(_motion, color: widget.color, pen: widget.pen),
    );
  }
}

/// Where the wave is right now. The painter listens to it, so that a moving
/// wave rebuilds no widgets.
class _WaveMotion extends ChangeNotifier {
  _WaveMotion(this.tone);

  CorrectionVariantKind tone;
  double _amplitude = 1;
  double _phase = 0;
  double _pace = 0;
  double _clock = 0;

  /// Periods per second.
  static const Map<CorrectionVariantKind, double> _paces = {
    CorrectionVariantKind.balanced: 0.9,
    CorrectionVariantKind.casual: 1.25,
    CorrectionVariantKind.formal: 0.65,
    CorrectionVariantKind.concise: 0.6,
  };

  void settle(ToneWave wave) {
    _amplitude = wave.amplitude;
    _phase = 0;
    _pace = 0;
    notifyListeners();
  }

  bool isSettled(ToneWave wave) =>
      !wave.isRunning &&
      _pace == 0 &&
      _amplitude == wave.amplitude &&
      _phase % 1 == 0;

  bool advance(ToneWave wave, double seconds) {
    _pace = approach(_pace, wave.isRunning ? 1 : 0, seconds, 0.14);
    _amplitude = approach(_amplitude, wave.amplitude, seconds, 0.09);
    _clock += seconds;
    _phase += _pace * _paces[tone]! * seconds;
    if (!wave.isRunning) {
      // It runs out to the next whole period, never back.
      final rest = (_phase + 0.3).roundToDouble();
      _phase = approach(_phase, rest, seconds, 0.16);
    }
    notifyListeners();
    return !isSettled(wave);
  }

  void paint(Canvas canvas, Size size, Color color, WavePen? pen) {
    if (size.isEmpty) return;
    final breath =
        1 - 0.28 * _pace * (0.5 + 0.5 * math.sin(_turn * _clock * 0.7));
    final usedPen = pen ?? wavePenFor(size.height);
    final path = toneWavePath(
      tone,
      size,
      pen: usedPen,
      amplitude: _amplitude * breath,
      phase: _phase,
      stretch: 1 + 0.32 * _pace,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = usedPen.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.motion, {required this.color, required this.pen})
    : super(repaint: motion);

  final _WaveMotion motion;
  final Color color;
  final WavePen? pen;

  @override
  void paint(Canvas canvas, Size size) =>
      motion.paint(canvas, size, color, pen);

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.color != color ||
      oldDelegate.pen != pen;
}
