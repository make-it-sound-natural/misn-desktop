import 'dart:math' as math;
import 'dart:ui';

const double _turn = 2 * math.pi;
final _arabic = RegExp(r'\p{Script=Arabic}', unicode: true);

/// A number from 0 to 1 that is always the same for a [seed].
///
/// It makes one pen stroke unlike the next, and each of them the same whenever
/// it is drawn again.
double penChance(double seed) {
  final x = math.sin(seed * 78.233 + 1) * 43758.5453;
  return x - x.floorToDouble();
}

/// The points of a nearly level line from [left] to [right], as a steady hand
/// draws it.
///
/// It is [y] high in the middle, rises by [lean] px on its way and sways a
/// little, differently for every [seed].
List<Offset> penLevel(
  double left,
  double right,
  double y, {
  required double seed,
  required double lean,
}) {
  final steps = math.max(6, ((right - left) / 9).round());
  return [
    for (var i = 0; i <= steps; i++)
      _sway(
        left + (right - left) * i / steps,
        y + lean * (0.5 - i / steps),
        seed,
      ),
  ];
}

Offset _sway(double x, double y, double seed) => Offset(
  x,
  y +
      0.65 * math.sin(x / 27 + _turn * penChance(seed)) +
      0.22 * math.sin(x / 7 + _turn * penChance(seed + 0.5)),
);

/// The outline of a stroke along two or more [points], to be filled.
///
/// It is [width] px wide where the pen is pressed most, a bit before the
/// middle, and gets thinner towards both ends.
Path penStroke(List<Offset> points, double width) {
  final last = points.length - 1;
  final above = <Offset>[];
  final below = <Offset>[];
  for (var i = 0; i <= last; i++) {
    final along = points[math.min(last, i + 1)] - points[math.max(0, i - 1)];
    final length = along == Offset.zero ? 1.0 : along.distance;
    final press =
        0.4 + 0.6 * math.pow(math.sin(math.pi * (0.14 + 0.82 * i / last)), 0.7);
    final side = Offset(along.dy, -along.dx) / length * (width / 2 * press);
    above.add(points[i] + side);
    below.add(points[i] - side);
  }
  final path = Path()..moveTo(above.first.dx, above.first.dy);
  _addCurve(path, above);
  path.lineTo(below.last.dx, below.last.dy);
  _addCurve(path, below.reversed.toList());
  return path..close();
}

/// A stroke over a removed [word], from the left to the right side of its
/// [letters], differently for every [seed].
Path penStrike(Rect letters, String word, {required double seed}) {
  // In Arabic the joins of the letters lie lower than the middle, and a line
  // through them would hide the word.
  final height = _arabic.hasMatch(word) ? 0.52 : 0.58;
  return penStroke(
    penLevel(
      letters.left,
      letters.right,
      letters.top + letters.height * height,
      seed: seed,
      lean: 1.5 + penChance(seed),
    ),
    math.max(2, letters.height * 0.11),
  );
}

/// Paints a [stroke] as far as the pen has come: [share] of the way, seen from
/// [start], where it begins.
void drawPenStroke(
  Canvas canvas,
  Path stroke,
  Paint ink, {
  required double start,
  required double share,
}) {
  canvas
    ..save()
    ..translate(start, 0)
    ..scale(share, 1)
    ..translate(-start, 0)
    ..drawPath(stroke, ink)
    ..restore();
}

/// Goes on along [points], from the first to the last one, without corners.
void _addCurve(Path path, List<Offset> points) {
  Offset middle(int i) => (points[i] + points[i + 1]) / 2;

  path.lineTo(middle(0).dx, middle(0).dy);
  for (var i = 1; i < points.length - 1; i++) {
    path.quadraticBezierTo(
      points[i].dx,
      points[i].dy,
      middle(i).dx,
      middle(i).dy,
    );
  }
  path.lineTo(points.last.dx, points.last.dy);
}
