import 'dart:math' as math;
import 'dart:ui' show Offset;

/// How fast the wave of the logo flows while the logo rests, in periods per
/// second.
const double slowLogoFlow = 0.55;

const double _turn = 2 * math.pi;

/// The wave in the ring of the logo as [count] short lines. It is drawn around
/// zero, for a ring with a radius of 28.
///
/// The wave of the logo has the [height] 1. It has flown by [phase] periods and
/// flows on with [flow] periods per second. For [seconds] it has breathed: with
/// the [pace] 0 it holds its breath.
List<Offset> logoWave({
  required double height,
  required double flow,
  required double phase,
  required double seconds,
  required int count,
  double pace = 1,
}) {
  final breath =
      1 + flow * (0.38 * pace * math.sin(_turn * seconds * 1.15) - 0.12);
  final hold = _holdOf(flow: flow, phase: phase);
  return [
    for (var i = 0; i <= count; i++)
      Offset(
        (i / count - 0.5) * 42,
        -12.9 *
            height *
            breath *
            math.sin(_turn * (i / count - phase)) *
            (1 - hold * math.pow(2 * i / count - 1, 4)),
      ),
  ];
}

/// How firmly the ends of the wave are held, from 0 to 1.
///
/// Like those of a string they stay put as long as it flows, and after that
/// until it is nearly home. If they swung, they would hit the ring.
double _holdOf({required double flow, required double phase}) {
  final toHome = (phase - phase.roundToDouble()).abs();
  return 1 - math.max(0, 1 - flow / slowLogoFlow) * math.max(0, 1 - 5 * toHome);
}
