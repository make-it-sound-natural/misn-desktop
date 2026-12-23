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
