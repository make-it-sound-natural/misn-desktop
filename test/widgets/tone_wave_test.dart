import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

const _size = Size(148, 40);

void main() {
  group('toneWavePath', () {
    for (final tone in CorrectionVariantKind.values) {
      test('${tone.name} stays inside its box while it travels', () {
        final edge = wavePenFor(_size.height).stroke / 2;
        final inside = (Offset.zero & _size).deflate(edge).inflate(0.01);

        for (var phase = 0.0; phase < 2; phase += 0.05) {
          for (final stretch in [1.0, 1.32]) {
            final bounds = toneWavePath(
              tone,
              _size,
              phase: phase,
              stretch: stretch,
            ).getBounds();

            expect(inside.contains(bounds.topLeft), isTrue);
            expect(inside.contains(bounds.bottomRight), isTrue);
            expect(bounds.left, moreOrLessEquals(edge, epsilon: 0.01));
            expect(
              bounds.right,
              moreOrLessEquals(_size.width - edge, epsilon: 0.01),
            );
          }
        }
      });
    }

    test('balanced starts and ends in the middle', () {
      final line = toneWavePath(
        CorrectionVariantKind.balanced,
        _size,
      ).computeMetrics().single;

      expect(line.getTangentForOffset(0)!.position.dy, 20);
      expect(
        line.getTangentForOffset(line.length)!.position.dy,
        moreOrLessEquals(20, epsilon: 0.01),
      );
    });

    test('is flat at an amplitude of zero', () {
      for (final tone in CorrectionVariantKind.values) {
        final bounds = toneWavePath(tone, _size, amplitude: 0).getBounds();

        expect(bounds.height, 0);
      }
    });

    test('copes with a box that has no room', () {
      for (final tone in CorrectionVariantKind.values) {
        expect(() => toneWavePath(tone, Size.zero), returnsNormally);
      }
    });

    const wide = Size(240, 40);

    test('goes through its points while it travels', () {
      void check(CorrectionVariantKind tone, List<Offset> points) {
        final path = toneWavePath(
          tone,
          wide,
          phase: 0.3,
          stretch: 1.32,
          amplitude: 0.86,
        );
        for (final point in points) {
          expect(path, _goesThrough(point), reason: tone.name);
        }
      }

      check(CorrectionVariantKind.balanced, const [
        Offset(3, 33.9),
        Offset(33, 6.6),
        Offset(52.5, 20.1),
        Offset(99, 5.4),
      ]);
      check(CorrectionVariantKind.casual, const [
        Offset(3, 28),
        Offset(33, 5.5),
        Offset(52.5, 29.9),
        Offset(99, 10.9),
      ]);
      check(CorrectionVariantKind.formal, const [
        Offset(3, 5.4),
        Offset(6.1, 34.6),
        Offset(37, 5.4),
        Offset(222.3, 5.4),
        Offset(237, 5.4),
      ]);
      check(CorrectionVariantKind.concise, const [
        Offset(3, 20),
        Offset(171.8, 20),
        Offset(183.2, 5.4),
        Offset(197.2, 34.6),
        Offset(208.6, 20),
      ]);
    });

    test('keeps its periods when only a share of it is drawn', () {
      for (final tone in CorrectionVariantKind.values) {
        final bounds = toneWavePath(tone, wide, share: 0.4).getBounds();

        expect(bounds.left, moreOrLessEquals(3, epsilon: 0.01));
        expect(bounds.right, moreOrLessEquals(96.6, epsilon: 0.01));
      }
      final steps = toneWavePath(
        CorrectionVariantKind.formal,
        wide,
        share: 0.4,
      );
      expect(steps, _goesThrough(const Offset(14.7, 37)));
      expect(steps, _goesThrough(const Offset(84.9, 3)));
      expect(steps, _goesThrough(const Offset(96.6, 37)));
    });

    test('has a pulse that is as wide when it is flatter', () {
      final flat = toneWavePath(
        CorrectionVariantKind.concise,
        wide,
        amplitude: 0.2,
      );

      expect(flat, _goesThrough(const Offset(113, 16.6)));
      expect(flat, _goesThrough(const Offset(127, 23.4)));
    });
  });

  group('ToneWave', () {
    testWidgets('moves only while it runs, then comes to rest', (tester) async {
      await tester.pumpWidget(const _Wave());
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(const _Wave(isRunning: true));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(const _Wave());
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('runs from the start when it is built running', (tester) async {
      await tester.pumpWidget(const _Wave(isRunning: true));
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('stands still when motion is reduced', (tester) async {
      await tester.pumpWidget(const _Wave(isStill: true));
      await tester.pumpWidget(const _Wave(isRunning: true, isStill: true));
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is at full speed at once when it is built running', (
      tester,
    ) async {
      await tester.pumpWidget(const _Wave(isRunning: true));

      expect(
        _drawn(tester).path.getBounds(),
        toneWavePath(
          CorrectionVariantKind.casual,
          _size,
          amplitude: 0.86,
          stretch: 1.32,
        ).getBounds(),
      );
    });

    testWidgets('gets shorter by whole periods where there is less room', (
      tester,
    ) async {
      double end() => _drawn(tester).path.getBounds().right;

      await tester.pumpWidget(const _Wave());
      expect(end(), moreOrLessEquals(145, epsilon: 0.01));

      // Three periods of 47 px, of which two fit.
      await tester.pumpWidget(const _Wave(room: 120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(end(), inExclusiveRange(98, 145));
      await tester.pumpAndSettle();
      expect(end(), moreOrLessEquals(3 + 142 / 3 * 2, epsilon: 0.01));

      await tester.pumpWidget(const _Wave());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(end(), inExclusiveRange(98, 145));
      await tester.pumpAndSettle();
      expect(end(), moreOrLessEquals(145, epsilon: 0.01));
    });

    testWidgets('keeps one period in the smallest room', (tester) async {
      await tester.pumpWidget(const _Wave(room: 5));

      expect(
        _drawn(tester).path.getBounds().right,
        moreOrLessEquals(3 + 142 / 3, epsilon: 0.01),
      );
    });

    testWidgets('is short at once when motion is reduced', (tester) async {
      await tester.pumpWidget(const _Wave(isStill: true));
      await tester.pumpWidget(const _Wave(room: 120, isStill: true));

      expect(tester.hasRunningAnimations, isFalse);
      expect(
        _drawn(tester).path.getBounds().right,
        moreOrLessEquals(3 + 142 / 3 * 2, epsilon: 0.01),
      );
    });

    testWidgets('goes over to another colour', (tester) async {
      await tester.pumpWidget(const _Wave());
      await tester.pumpWidget(const _Wave(color: Colors.white));
      await tester.pump(const Duration(milliseconds: 60));

      final between = _drawn(tester).paint.color;
      expect(between, isNot(isSameColorAs(Colors.orange)));
      expect(between, isNot(isSameColorAs(Colors.white)));

      await tester.pumpAndSettle();
      expect(_drawn(tester).paint.color, isSameColorAs(Colors.white));
    });

    testWidgets('shows another style at rest', (tester) async {
      await tester.pumpWidget(const _Wave());
      await tester.pumpWidget(
        const _Wave(tone: CorrectionVariantKind.concise),
      );

      expect(
        _drawn(tester).path.getBounds(),
        toneWavePath(CorrectionVariantKind.concise, _size).getBounds(),
      );
    });

    testWidgets('starts at the right where text does', (tester) async {
      const wave = _Wave(room: 120);
      await tester.pumpWidget(
        const Directionality(textDirection: TextDirection.rtl, child: wave),
      );

      expect(
        _waveFinder,
        paints
          ..translate(x: _size.width, y: 0)
          ..scale(x: -1, y: 1)
          ..path(),
      );
    });

    testWidgets('can be removed while it runs', (tester) async {
      await tester.pumpWidget(const _Wave(isRunning: true));
      await tester.pump(const Duration(milliseconds: 16));

      await tester.pumpWidget(const SizedBox());

      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('stops when less motion is asked for later', (tester) async {
    await tester.pumpWidget(const _Wave(isRunning: true));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(const _Wave(isRunning: true, isStill: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}

final Finder _waveFinder = find.descendant(
  of: find.byType(ToneWave),
  matching: find.byType(CustomPaint),
);

/// The line on the screen.
({Path path, Paint paint}) _drawn(WidgetTester tester) {
  late ({Path path, Paint paint}) drawn;
  expect(
    _waveFinder,
    paints..something((method, arguments) {
      if (method != #drawPath) return false;
      drawn = (path: arguments[0] as Path, paint: arguments[1] as Paint);
      return true;
    }),
  );
  return drawn;
}

Matcher _goesThrough(Offset point) => predicate<Path>((path) {
  final line = path.computeMetrics().single;
  var nearest = double.infinity;
  for (var at = 0.0; at <= line.length; at += 0.05) {
    final far = (line.getTangentForOffset(at)!.position - point).distance;
    nearest = math.min(nearest, far);
  }
  return nearest < 0.15;
}, 'goes through $point');

class _Wave extends StatelessWidget {
  const _Wave({
    this.tone = CorrectionVariantKind.casual,
    this.color = Colors.orange,
    this.isRunning = false,
    this.isStill = false,
    this.room,
  });

  final CorrectionVariantKind tone;
  final Color color;
  final bool isRunning;
  final bool isStill;
  final double? room;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: isStill),
      child: Center(
        child: SizedBox.fromSize(
          size: _size,
          child: ToneWave(
            tone: tone,
            color: color,
            isRunning: isRunning,
            room: room,
          ),
        ),
      ),
    );
  }
}
