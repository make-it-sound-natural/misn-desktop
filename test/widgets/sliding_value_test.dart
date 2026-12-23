import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/sliding_value.dart';

void main() {
  testWidgets('slides to its target and stays there', (tester) async {
    final value = SlidingValue(0, vsync: tester, curve: Curves.linear)
      ..slideTo(10);
    expect(value.value, 0);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(value.value, 5);

    await tester.pumpAndSettle();
    expect(value.value, 10);
    value.dispose();
  });

  testWidgets('a new target is reached from where it is', (tester) async {
    final value = SlidingValue(0, vsync: tester, curve: Curves.linear)
      ..slideTo(10);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    value.slideTo(0);
    expect(value.value, 5);
    await tester.pumpAndSettle();
    expect(value.value, 0);
    value.dispose();
  });

  testWidgets('the same target again changes nothing', (tester) async {
    final value = SlidingValue(0, vsync: tester, curve: Curves.linear)
      ..slideTo(10);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    value.slideTo(10);
    await tester.pump(const Duration(milliseconds: 120));
    expect(value.value, 10);
    value.dispose();
  });

  testWidgets('is there at once without motion', (tester) async {
    var changes = 0;
    final value = SlidingValue(0, vsync: tester)
      ..addListener(() => changes++)
      ..slideTo(10, isInstant: true);

    expect(value.value, 10);
    expect(changes, 1);
    value.dispose();
  });
}
