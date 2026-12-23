import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/delayed_share.dart';

void main() {
  late double share;

  /// Shows it, or lets it go, with a pause of 300 ms before it comes.
  Future<void> pumpShare(WidgetTester tester, {required bool isOn}) =>
      tester.pumpWidget(
        DelayedShare(
          isOn: isOn,
          delay: Duration(milliseconds: isOn ? 300 : 0),
          duration: const Duration(milliseconds: 100),
          curve: Curves.linear,
          builder: (context, value, child) {
            share = value;
            return child!;
          },
          child: const SizedBox(),
        ),
      );

  testWidgets('starts at its end', (tester) async {
    await pumpShare(tester, isOn: true);
    expect(share, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('comes after its pause and goes at once', (tester) async {
    await pumpShare(tester, isOn: false);
    expect(share, 0);

    await pumpShare(tester, isOn: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(share, 0);
    await tester.pump(const Duration(milliseconds: 50));
    expect(share, moreOrLessEquals(0.5));
    await tester.pump(const Duration(milliseconds: 50));
    expect(share, 1);

    await pumpShare(tester, isOn: false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(share, moreOrLessEquals(0.5));
    await tester.pumpAndSettle();
    expect(share, 0);
  });

  testWidgets('is never seen when it is turned back in the pause', (
    tester,
  ) async {
    await pumpShare(tester, isOn: false);
    await pumpShare(tester, isOn: true);
    await tester.pump(const Duration(milliseconds: 280));

    await pumpShare(tester, isOn: false);
    while (tester.binding.hasScheduledFrame) {
      expect(share, 0);
      await tester.pump(const Duration(milliseconds: 16));
    }
  });
}
