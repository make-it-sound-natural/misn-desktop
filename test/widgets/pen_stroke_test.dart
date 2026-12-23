import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/pen_stroke.dart';

void main() {
  group('penChance', () {
    test('gives every seed its own number', () {
      expect(penChance(0), moreOrLessEquals(0.5462073519520345));
      expect(penChance(0.5), moreOrLessEquals(0.7778127117235272));
      expect(penChance(1), moreOrLessEquals(0.7561292639074964));
      expect(penChance(2), moreOrLessEquals(0.3582822731077613));
      expect(penChance(7.5), moreOrLessEquals(0.9787653463645256));
    });

    test('stays between 0 and 1', () {
      for (var seed = 0.0; seed < 500; seed += 0.5) {
        expect(penChance(seed), inInclusiveRange(0, 1));
      }
    });
  });

  group('penLevel', () {
    test('sways a little around a line that rises', () {
      expect(
        penLevel(20, 74, 15, seed: 3, lean: 2),
        _nearly(const [
          Offset(20, 15.561),
          Offset(29, 15.176),
          Offset(38, 14.6866),
          Offset(47, 14.4592),
          Offset(56, 14.5571),
          Offset(65, 14.6258),
          Offset(74, 14.3732),
        ]),
      );
    });

    test('has a point for every nine pixels, but never less than seven', () {
      final long = penLevel(0, 200, 30, seed: 0, lean: 1.4);

      expect(long, hasLength(23));
      expect(
        [long.first, long[11], long.last],
        _nearly(const [
          Offset(0, 30.2973),
          Offset(100, 30.5593),
          Offset(200, 28.8539),
        ]),
      );
      expect(penLevel(0, 4, 30, seed: 0, lean: 1.4), hasLength(7));
    });
  });

  group('penStroke', () {
    const line = [
      Offset(0, 10),
      Offset(10, 10),
      Offset(20, 10),
      Offset(30, 10),
      Offset(40, 10),
    ];

    test('is widest where the pen is pressed most', () {
      final stroke = penStroke(line, 4);

      double widthAt(double x) {
        final inside = [
          for (var y = 7.0; y < 13; y += 0.01)
            if (stroke.contains(Offset(x, y))) y,
        ];
        return inside.last - inside.first;
      }

      expect(widthAt(0.5), moreOrLessEquals(3, epsilon: 0.1));
      expect(widthAt(20), moreOrLessEquals(3.95, epsilon: 0.1));
      expect(widthAt(39.5), moreOrLessEquals(2.25, epsilon: 0.1));
    });

    test('ends where the line ends', () {
      final bounds = penStroke(line, 4).getBounds();

      expect(bounds.left, 0);
      expect(bounds.right, 40);
      expect(bounds.center.dy, moreOrLessEquals(10, epsilon: 0.01));
    });

    test('follows a line that sways', () {
      final outline = penStroke(
        penLevel(20, 74, 15, seed: 3, lean: 2),
        3,
      ).computeMetrics().single;
      final drawn = [
        for (var at = 0.0; at < outline.length; at += 0.02)
          outline.getTangentForOffset(at)!.position,
      ];

      expect(outline.isClosed, isTrue);
      for (final point in const [
        Offset(20, 14.5),
        Offset(33.4, 13.5),
        Offset(51.5, 13.1),
        Offset(74, 13.6),
        Offset(74, 15.2),
        Offset(51.5, 16),
        Offset(33.6, 16.3),
        Offset(20, 16.7),
      ]) {
        final distances = drawn.map((it) => (it - point).distance);
        expect(distances.reduce(math.min), lessThan(0.08), reason: '$point');
      }
    });

    test('copes with points that lie on each other', () {
      final stroke = penStroke(const [Offset(5, 5), Offset(5, 5)], 3);

      expect(stroke.getBounds(), const Rect.fromLTRB(5, 5, 5, 5));
    });
  });
}

Matcher _nearly(List<Offset> points) => pairwiseCompare(
  points,
  (Offset expected, Offset actual) => (expected - actual).distance < 0.0001,
  'nearly',
);
