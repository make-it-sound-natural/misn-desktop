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

  testWidgets('waits before it moves', (tester) async {
    final value = SlidingValue(0, vsync: tester, curve: Curves.linear)
      ..slideTo(
        10,
        delay: const Duration(milliseconds: 100),
        duration: const Duration(milliseconds: 200),
      );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(value.value, moreOrLessEquals(0));

    await tester.pump(const Duration(milliseconds: 100));
    expect(value.value, moreOrLessEquals(5));

    await tester.pump(const Duration(milliseconds: 100));
    expect(value.value, 10);

    // The next way takes the usual time again.
    value.slideTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(value.value, 5);
    await tester.pumpAndSettle();
    value.dispose();
  });

  testWidgets('does not move when it is turned back while it waits', (
    tester,
  ) async {
    final value = SlidingValue(0, vsync: tester)
      ..slideTo(10, delay: const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));

    value.slideTo(0);
    while (tester.binding.hasScheduledFrame) {
      expect(value.value, 0);
      await tester.pump(const Duration(milliseconds: 16));
    }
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
