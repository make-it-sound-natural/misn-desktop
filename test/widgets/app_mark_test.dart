import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';

void main() {
  testWidgets('comes to rest in every pose that shows a result', (
    tester,
  ) async {
    const results = [
      AppMarkPose.success,
      AppMarkPose.cancelled,
      AppMarkPose.error,
      AppMarkPose.off,
      AppMarkPose.rest,
    ];
    for (final result in results) {
      await tester.pumpWidget(const _Mark(AppMarkPose.running));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpWidget(_Mark(result));
      await tester.pumpAndSettle();

      expect(tester.hasRunningAnimations, isFalse, reason: result.name);
    }
  });

  testWidgets('is at rest when it is built with a result', (tester) async {
    await tester.pumpWidget(const _Mark(AppMarkPose.success));

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('shows the result at once when motion is reduced', (
    tester,
  ) async {
    await tester.pumpWidget(const _Mark(AppMarkPose.running, isStill: true));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(const _Mark(AppMarkPose.success, isStill: true));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('can be removed while it turns', (tester) async {
    await tester.pumpWidget(const _Mark(AppMarkPose.running));
    await tester.pump(const Duration(milliseconds: 16));

    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the wave off the ring while it flows and after that', (
    tester,
  ) async {
    Future<void> show(AppMarkPose pose, {required int frames}) async {
      await tester.pumpWidget(_Mark(pose));
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_roomInRing(tester), greaterThan(1), reason: '$pose, frame $i');
      }
    }

    for (final pose in [AppMarkPose.hover, AppMarkPose.running]) {
      // It may stop at any place of the wave.
      for (var frames = 10; frames < 130; frames += 20) {
        await show(pose, frames: frames);
        await show(AppMarkPose.rest, frames: 80);
      }
    }
  });

  test('colours compare by value', () {
    AppMarkColors colors(Color wave) => AppMarkColors(
      arcs: List.filled(6, Colors.red),
      wave: wave,
      tint: Colors.grey,
    );

    expect(colors(Colors.black), colors(Colors.black));
    expect(colors(Colors.black).hashCode, colors(Colors.black).hashCode);
    expect(colors(Colors.black), isNot(colors(Colors.white)));
  });

  testWidgets('stops when less motion is asked for later', (tester) async {
    await tester.pumpWidget(const _Mark(AppMarkPose.running));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(const _Mark(AppMarkPose.running, isStill: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}

/// How far the wave is from the ring where it comes closest to it.
double _roomInRing(WidgetTester tester) {
  final canvas = TestRecordingCanvas();
  tester
      .renderObject(find.byType(CustomPaint))
      .paint(TestRecordingPaintingContext(canvas), Offset.zero);
  final calls = [for (final call in canvas.invocations) call.invocation];
  final arc = calls.firstWhere((call) => call.memberName == #drawArc);
  final line = calls.firstWhere((call) => call.memberName == #drawPath);
  final [ring as Rect, ..., arcPen as Paint] = arc.positionalArguments;
  final [wave as Path, wavePen as Paint] = line.positionalArguments;
  final way = wave.computeMetrics().single;
  var reach = 0.0;
  for (var at = 0.0; at <= way.length; at += 0.5) {
    reach = math.max(reach, way.getTangentForOffset(at)!.position.distance);
  }
  return ring.width / 2 -
      arcPen.strokeWidth / 2 -
      (reach + wavePen.strokeWidth / 2);
}

class _Mark extends StatelessWidget {
  const _Mark(this.pose, {this.isStill = false});

  final AppMarkPose pose;
  final bool isStill;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: isStill),
      child: Center(
        child: AppMark(
          pose: pose,
          size: 62,
          colors: const AppMarkColors(
            arcs: [
              Colors.red,
              Colors.orange,
              Colors.green,
              Colors.blue,
              Colors.purple,
              Colors.pink,
            ],
            wave: Colors.black,
            tint: Colors.grey,
          ),
        ),
      ),
    );
  }
}
