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

    testWidgets('can be removed while it runs', (tester) async {
      await tester.pumpWidget(const _Wave(isRunning: true));
      await tester.pump(const Duration(milliseconds: 16));

      await tester.pumpWidget(const SizedBox());

      expect(tester.takeException(), isNull);
    });
  });
}

class _Wave extends StatelessWidget {
  const _Wave({this.isRunning = false, this.isStill = false});

  final bool isRunning;
  final bool isStill;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: isStill),
      child: Center(
        child: SizedBox.fromSize(
          size: _size,
          child: ToneWave(
            tone: CorrectionVariantKind.casual,
            color: Colors.orange,
            isRunning: isRunning,
          ),
        ),
      ),
    );
  }
}
