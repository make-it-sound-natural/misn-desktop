import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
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
/// starts and ends in the middle. [share] draws only that part of the line,
/// from its start: the periods stay as long as they are.
Path toneWavePath(
  CorrectionVariantKind tone,
  Size size, {
  WavePen? pen,
  double amplitude = 1,
  double phase = 0,
  double stretch = 1,
  double share = 1,
}) {
  final usedPen = pen ?? wavePenFor(size.height);
  final (:stroke, :period) = usedPen;
  final width = size.width - stroke;
  if (width <= 0) return Path();
  final line = (
    left: stroke / 2,
    middle: size.height / 2,
    width: width * share,
    height: math.max<double>(0, (size.height - stroke) / 2) * amplitude,
    step: width / _periodsIn(size.width, usedPen) * stretch,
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
    CorrectionVariantKind.concise => _pulse(
      line,
      phase,
      widest: math.min(size.height * 0.46, stroke * 3.5),
    ),
  };
}

/// How many periods a line has that fills [width].
int _periodsIn(double width, WavePen pen) =>
    math.max(1, ((width - pen.stroke) / pen.period).round());

/// The part of a line as long as [width] that ends inside [room] with a whole
/// period. One period is left even in the smallest room.
double _shareIn(double room, double width, WavePen pen) {
  final all = _periodsIn(width, pen);
  final fitting = (room - pen.stroke) / (width - pen.stroke) * all;
  return fitting.clamp(1, all).floor() / all;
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

  var y = level(0);
  final path = Path()..moveTo(line.left, y);
  final periods = line.width / line.step;
  for (var i = (2 * (0.25 - phase) + 1e-6).ceil(); ; i++) {
    final x = i / 2 + phase - 0.25;
    if (x >= periods - 0.001) break;
    if (x <= 0) continue;
    path.lineTo(line.left + x * line.step, y);
    y = level(x + 0.01);
    path.lineTo(line.left + x * line.step, y);
  }
  return path..lineTo(line.left + line.width, y);
}

Path _pulse(_Line line, double phase, {required double widest}) {
  final right = line.left + line.width;
  final at = (0.5 + phase) % 1;
  final x = line.left + line.width * at;
  final reach = math.min(widest, line.width / 5);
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

/// The wave of a style, as long and as high as its box.
///
/// It is drawn in the reading direction. Whatever changes, its height, its
/// length or its colour, goes over smoothly.
class ToneWave extends StatefulWidget {
  /// Creates the wave of [tone].
  const ToneWave({
    required this.tone,
    required this.color,
    super.key,
    this.pen,
    this.amplitude = 1,
    this.isRunning = false,
    this.room,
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

  /// How much of the box can be seen, for a box that is cut off.
  ///
  /// The line gets shorter by whole periods until it ends inside the room, and
  /// slides back to its full length when this becomes null.
  final double? room;

  @override
  State<ToneWave> createState() => _ToneWaveState();
}

class _ToneWaveState extends State<ToneWave>
    with SingleTickerProviderStateMixin, SettlingMotion {
  late final _WaveMotion _motion = _WaveMotion(widget);

  /// Also known when there is no more room to keep, until the line has slid
  /// back to its full length.
  double? _lastRoom;

  @override
  void didUpdateWidget(ToneWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  /// Goes over to what the widget asks for from where the wave is now.
  void _follow() {
    _lastRoom = widget.room ?? _lastRoom;
    if (AppMotion.isReduced(context)) {
      stopMotion();
      _motion.settle(widget);
    } else if (!_motion.isSettled(widget)) {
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
    final isMirrored = Directionality.maybeOf(context) == TextDirection.rtl;
    // A wave that travels draws only itself anew, not what stands around it.
    return RepaintBoundary(
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: widget.color),
        duration: AppMotion.of(context, AppMotion.move),
        curve: Curves.ease,
        builder: (context, color, _) => CustomPaint(
          size: Size.infinite,
          painter: _WavePainter(
            _motion,
            tone: widget.tone,
            color: color ?? widget.color,
            pen: widget.pen,
            room: _lastRoom,
            isMirrored: isMirrored,
          ),
        ),
      ),
    );
  }
}

/// Where the wave is right now. The painter listens to it, so that a moving
/// wave rebuilds no widgets.
class _WaveMotion extends ChangeNotifier {
  _WaveMotion(ToneWave wave)
    : amplitude = wave.amplitude,
      pace = wave.isRunning ? 1 : 0,
      shortening = wave.room == null ? 0 : 1;

  double amplitude;

  /// How fast it travels, 1 is full speed.
  double pace;

  /// How far the line has gone from its full length, 0, to the part of it that
  /// fits into the room, 1.
  double shortening;

  /// How far it has travelled, in periods.
  double phase = 0;
  double _clock = 0;

  /// Periods per second.
  static const Map<CorrectionVariantKind, double> _paces = {
    CorrectionVariantKind.balanced: 0.9,
    CorrectionVariantKind.casual: 1.25,
    CorrectionVariantKind.formal: 0.65,
    CorrectionVariantKind.concise: 0.6,
  };

  /// While the wave travels it swells a little.
  double get breath =>
      1 - 0.28 * pace * (0.5 + 0.5 * math.sin(_turn * _clock * 0.7));

  /// Stands still in the shape that [wave] asks for.
  void settle(ToneWave wave) {
    amplitude = wave.amplitude;
    shortening = wave.room == null ? 0 : 1;
    phase = 0;
    pace = 0;
    notifyListeners();
  }

  bool isSettled(ToneWave wave) =>
      !wave.isRunning &&
      pace == 0 &&
      amplitude == wave.amplitude &&
      shortening == (wave.room == null ? 0 : 1) &&
      phase % 1 == 0;

  bool advance(ToneWave wave, double seconds) {
    pace = approach(pace, wave.isRunning ? 1 : 0, seconds, 0.14);
    amplitude = approach(amplitude, wave.amplitude, seconds, 0.09);
    shortening = approach(
      shortening,
      wave.room == null ? 0 : 1,
      seconds,
      0.05,
    );
    _clock += seconds;
    phase += pace * _paces[wave.tone]! * seconds;
    if (!wave.isRunning) {
      // It runs out to the next whole period, never back.
      phase = approach(phase, (phase + 0.3).roundToDouble(), seconds, 0.16);
    }
    notifyListeners();
    return !isSettled(wave);
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(
    this.motion, {
    required this.tone,
    required this.color,
    required this.pen,
    required this.room,
    required this.isMirrored,
  }) : super(repaint: motion);

  final _WaveMotion motion;
  final CorrectionVariantKind tone;
  final Color color;
  final WavePen? pen;
  final double? room;
  final bool isMirrored;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = this.pen ?? wavePenFor(size.height);
    if (size.width <= pen.stroke) return;
    final room = this.room;
    final shortest = room == null ? 1.0 : _shareIn(room, size.width, pen);
    if (isMirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    canvas.drawPath(
      toneWavePath(
        tone,
        size,
        pen: pen,
        amplitude: motion.amplitude * motion.breath,
        phase: motion.phase,
        stretch: 1 + 0.32 * motion.pace,
        share: 1 + (shortest - 1) * motion.shortening,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = pen.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.tone != tone ||
      oldDelegate.color != color ||
      oldDelegate.pen != pen ||
      oldDelegate.room != room ||
      oldDelegate.isMirrored != isMirrored;
}
