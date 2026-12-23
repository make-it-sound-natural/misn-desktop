import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/settling_motion.dart';

/// What the mark of the app shows.
enum AppMarkPose {
  /// The logo: six arcs around a wave.
  rest,

  /// Under the pointer: the wave stands higher and starts to flow.
  hover,

  /// Nothing to do: grey and flatter.
  off,

  /// At work: the ring turns, the wave flows.
  running,

  /// Done: the wave turns into a check mark.
  success,

  /// Stopped: the wave is a flat line.
  cancelled,

  /// Failed: the ring is broken around an exclamation mark.
  error;

  /// Whether the whole mark takes one colour.
  bool get isTinted => switch (this) {
    off || success || cancelled || error => true,
    rest || hover || running => false,
  };
}

/// Colours of the mark.
@immutable
class AppMarkColors {
  /// Creates the colours of the mark.
  const AppMarkColors({
    required this.arcs,
    required this.wave,
    required this.tint,
  });

  /// The six arcs, clockwise from the right.
  final List<Color> arcs;

  /// The wave.
  final Color wave;

  /// The one colour of a tinted pose, see [AppMarkPose.isTinted].
  final Color tint;

  @override
  bool operator ==(Object other) =>
      other is AppMarkColors &&
      other.wave == wave &&
      other.tint == tint &&
      _sameArcs(other.arcs, arcs);

  static bool _sameArcs(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(wave, tint, Object.hashAll(arcs));
}

/// The logo as a living sign: it turns while the app works and becomes a check
/// mark or an exclamation mark afterwards.
class AppMark extends StatefulWidget {
  /// Creates the mark in a [pose].
  const AppMark({
    required this.pose,
    required this.colors,
    required this.size,
    super.key,
  });

  /// What it shows. A change moves it there from where it is.
  final AppMarkPose pose;

  /// Its colours.
  final AppMarkColors colors;

  /// Width and height.
  final double size;

  @override
  State<AppMark> createState() => _AppMarkState();
}

class _AppMarkState extends State<AppMark>
    with SingleTickerProviderStateMixin, SettlingMotion {
  late final _MarkMotion _motion = _MarkMotion()..settle(widget.pose);

  @override
  void didUpdateWidget(AppMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose == widget.pose) return;
    if (AppMotion.isReduced(context)) {
      _motion.settle(widget.pose);
    } else {
      startMotion();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isReduced(context)) {
      stopMotion();
      _motion.settle(widget.pose);
    } else if (!_motion.isSettled(widget.pose)) {
      startMotion();
    }
  }

  @override
  bool advance(double seconds) => _motion.advance(widget.pose, seconds);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(widget.size),
      painter: _MarkPainter(_motion, colors: widget.colors),
    );
  }
}

typedef _Pose = ({
  double gap,
  double amplitude,
  double spin,
  double flow,
  double crack,
  List<Offset>? sign,
});

const double _turn = 2 * math.pi;
const int _points = 80;

/// Where the ring breaks, in degrees.
const double _breakAngle = -38;

/// How fast the wave flows under the pointer, in periods per second.
const double _slowFlow = 0.55;

/// The drawing is 62 units wide with its centre at zero.
const double _box = 62;

final List<Offset> _check = _sign(const [
  (Offset(-13.4, 0.8), 0),
  (Offset(-4.4, 9.8), 0.325),
  (Offset(14, -9.8), 0.675),
]);
final List<Offset> _bang = _sign(const [
  (Offset(0, -14.2), 0),
  (Offset(0, 3.4), 1),
]);

/// A sign as evenly spread points, so that the wave can turn into it. Every
/// corner says which share of the points leads up to it.
List<Offset> _sign(List<(Offset, double)> corners) {
  final points = [corners.first.$1];
  for (var i = 1; i < corners.length; i++) {
    final (to, share) = corners[i];
    final from = corners[i - 1].$1;
    final count = (share * _points).round();
    for (var k = 1; k <= count; k++) {
      points.add(Offset.lerp(from, to, k / count)!);
    }
  }
  return points;
}

_Pose _poseOf(AppMarkPose pose) => switch (pose) {
  AppMarkPose.rest => _still(amplitude: 1),
  AppMarkPose.hover => (
    gap: 0,
    amplitude: 1.32,
    spin: 0,
    flow: _slowFlow,
    crack: 0,
    sign: null,
  ),
  AppMarkPose.off => _still(amplitude: 0.7),
  AppMarkPose.running => (
    gap: 8.5,
    amplitude: 1,
    spin: 0.55,
    flow: 1,
    crack: 0,
    sign: null,
  ),
  AppMarkPose.success => _still(amplitude: 0, sign: _check),
  AppMarkPose.cancelled => _still(amplitude: 0),
  AppMarkPose.error => _still(amplitude: 0, sign: _bang, crack: 1),
};

_Pose _still({
  required double amplitude,
  List<Offset>? sign,
  double crack = 0,
}) => (
  gap: 0,
  amplitude: amplitude,
  spin: 0,
  flow: 0,
  crack: crack,
  sign: sign,
);

/// The mark right now, on its way to a pose.
class _MarkMotion extends ChangeNotifier {
  double gap = 0;
  double amplitude = 1;
  double spin = 0;
  double flow = 0;
  double crack = 0;

  /// How far the wave has turned into [sign].
  double morph = 0;
  List<Offset>? sign;

  /// Of the ring, in degrees.
  double angle = 0;

  /// Of the wave, in periods.
  double phase = 0;
  double clock = 0;

  /// How far the colours have turned into the one tint.
  double tint = 0;

  /// How firmly the ends of the wave are held, from 0 to 1.
  ///
  /// Like those of a string they stay put as long as it flows, and after that
  /// until it is nearly home. If they swung, they would hit the ring.
  double get hold {
    final toHome = (phase - phase.roundToDouble()).abs();
    return 1 - math.max(0, 1 - flow / _slowFlow) * math.max(0, 1 - 5 * toHome);
  }

  void settle(AppMarkPose pose) {
    final to = _poseOf(pose);
    gap = to.gap;
    amplitude = to.amplitude;
    spin = to.spin;
    flow = to.flow;
    crack = to.crack;
    sign = to.sign;
    morph = to.sign == null ? 0 : 1;
    angle = to.crack > 0 ? _breakAngle : 0;
    phase = 0;
    clock = 0;
    tint = pose.isTinted ? 1 : 0;
    notifyListeners();
  }

  bool isSettled(AppMarkPose pose) {
    final to = _poseOf(pose);
    return to.spin == 0 &&
        to.flow == 0 &&
        spin == 0 &&
        flow == 0 &&
        gap == to.gap &&
        amplitude == to.amplitude &&
        morph == (to.sign == null ? 0 : 1) &&
        crack == to.crack &&
        tint == (pose.isTinted ? 1 : 0) &&
        (angle - (to.crack > 0 ? _breakAngle : 0)) % 360 == 0 &&
        phase % 1 == 0;
  }

  bool advance(AppMarkPose pose, double seconds) {
    final to = _poseOf(pose);
    if (to.sign != null) sign = to.sign;
    gap = approach(gap, to.gap, seconds, 0.1);
    // Between a wave and a sign the line is flat for a moment: it folds, it
    // never tangles.
    amplitude = approach(
      amplitude,
      morph > 0.3 ? 0 : to.amplitude,
      seconds,
      to.sign == null ? 0.09 : 0.035,
    );
    if (to.sign == null || amplitude < 0.2) {
      morph = approach(morph, to.sign == null ? 0 : 1, seconds, 0.06);
    }
    crack = approach(crack, to.crack, seconds, 0.07);
    spin = approach(spin, to.spin, seconds, 0.16);
    flow = approach(flow, to.flow, seconds, 0.12);
    tint = approach(tint, pose.isTinted ? 1 : 0, seconds, 0.05);
    clock += seconds;
    angle += spin * 360 * seconds;
    phase += flow * seconds;
    if (to.spin == 0) {
      // Runs out to the end of the turn, never back.
      final rest =
          (angle / 360 - 0.02).ceilToDouble() * 360 +
          (to.crack > 0 ? _breakAngle : 0);
      angle = approach(angle, rest, seconds, 0.2, closeEnough: 0.1);
    }
    if (to.flow == 0) {
      phase = approach(phase, (phase + 0.3).roundToDouble(), seconds, 0.16);
    }
    if (morph == 0) sign = null;
    notifyListeners();
    return !isSettled(pose);
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.motion, {required this.colors}) : super(repaint: motion);

  final _MarkMotion motion;
  final AppMarkColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / _box);
    _paintRing(canvas);
    _paintLine(canvas);
    canvas.restore();
  }

  Paint _pen(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = Color.lerp(color, colors.tint, motion.tint)!;

  void _paintRing(Canvas canvas) {
    canvas
      ..save()
      ..rotate(motion.angle / 360 * _turn);
    for (var i = 0; i < 6; i++) {
      final crack = 17 * motion.crack;
      final from = 60 * i + motion.gap + (i % 3 == 0 ? crack : 0);
      final to = 60 * (i + 1) - motion.gap - (i % 3 == 2 ? crack : 0);
      canvas.drawArc(
        Rect.fromCircle(
          center: Offset(0, (i < 3 ? 2.2 : -2.2) * motion.crack),
          radius: 28,
        ),
        from / 360 * _turn,
        (to - from) / 360 * _turn,
        false,
        _pen(colors.arcs[i], 5.6),
      );
    }
    canvas.restore();
  }

  void _paintLine(Canvas canvas) {
    final breath =
        1 +
        motion.flow * 0.38 * math.sin(_turn * motion.clock * 1.15) -
        motion.flow * 0.12;
    final hold = motion.hold;
    final path = Path();
    for (var i = 0; i <= _points; i++) {
      final u = i / _points;
      var point = Offset(
        (u - 0.5) * 42,
        -12.9 *
            motion.amplitude *
            breath *
            math.sin(_turn * (u - motion.phase)) *
            (1 - hold * math.pow(2 * u - 1, 4)),
      );
      if (motion.sign case final sign?) {
        point = Offset.lerp(point, sign[i], motion.morph)!;
      }
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(path, _pen(colors.wave, 5.4));
    if (motion.crack > 0) {
      canvas.drawCircle(
        const Offset(0, 12.8),
        3.2 * motion.crack,
        Paint()..color = colors.tint,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      oldDelegate.motion != motion || oldDelegate.colors != colors;
}
