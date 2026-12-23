import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_shake.dart';

void main() {
  final child = find.byKey(const Key('child'));

  Future<void> pumpShake(
    WidgetTester tester,
    int misses, {
    bool reducesMotion = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reducesMotion),
      child: Center(
        child: AppShake(
          misses: misses,
          child: const SizedBox(key: Key('child'), width: 100, height: 40),
        ),
      ),
    ),
  );

  double left(WidgetTester tester) => tester.getTopLeft(child).dx;

  testWidgets('it shakes shortly when a check fails again', (tester) async {
    await pumpShake(tester, 3);
    final rest = left(tester);
    expect(tester.hasRunningAnimations, isFalse);

    await pumpShake(tester, 4);
    expect(left(tester), rest);
    final ways = <double>[];
    for (var time = 0; time < 300; time += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      ways.add(left(tester) - rest);
    }
    expect(ways, everyElement(inInclusiveRange(-4, 4)));
    expect(ways.where((way) => way < -3), isNotEmpty);
    expect(ways.where((way) => way > 3), isNotEmpty);
    expect(ways.last, closeTo(0, 0.01));

    await tester.pump(const Duration(milliseconds: 1));
    expect(left(tester), rest);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it stands still when the count starts anew', (tester) async {
    await pumpShake(tester, 3);
    await pumpShake(tester, 0);

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it stands still with less motion', (tester) async {
    await pumpShake(tester, 0, reducesMotion: true);
    await pumpShake(tester, 1, reducesMotion: true);

    expect(tester.hasRunningAnimations, isFalse);
  });
}
