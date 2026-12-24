import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool isBusy,
    bool isCalm = false,
    TextDirection textDirection = TextDirection.ltr,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: isCalm),
      child: MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        home: Directionality(
          textDirection: textDirection,
          child: Center(
            child: OutlinedButton(
              onPressed: () {},
              child: AppButtonLabel(
                icon: AppIcons.refresh,
                text: 'Refresh',
                isBusy: isBusy,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  double turnOf(WidgetTester tester) => tester
      .widget<RotationTransition>(
        find.descendant(
          of: find.byType(AppButtonLabel),
          matching: find.byType(RotationTransition),
        ),
      )
      .turns
      .value;

  testWidgets('a button with an icon is found by its type and its words', (
    tester,
  ) async {
    await pump(tester, isBusy: false);

    expect(find.widgetWithText(OutlinedButton, 'Refresh'), findsOneWidget);
  });

  testWidgets('the words have the room that the icon has around it', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      await pump(tester, isBusy: false, textDirection: direction);
      final button = tester.getRect(find.byType(OutlinedButton));
      final icon = tester.getRect(find.byType(AppIcon));
      final words = tester.getRect(find.text('Refresh'));
      final isRtl = direction == TextDirection.rtl;

      final before = isRtl ? button.right - icon.right : icon.left;
      final after = isRtl ? words.left : button.right - words.right;
      expect(
        isRtl ? after - button.left : after,
        (isRtl ? before : before - button.left) + 2,
        reason: '$direction',
      );
    }
  });

  testWidgets('the icon turns while busy and ends its turn', (tester) async {
    await pump(tester, isBusy: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(turnOf(tester), closeTo(1 / 3, 0.01));

    await pump(tester, isBusy: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(turnOf(tester), greaterThan(1 / 3));

    await tester.pumpAndSettle();
    expect(turnOf(tester), 1);
  });

  testWidgets('the icon rests when macOS asks for less motion', (
    tester,
  ) async {
    await pump(tester, isBusy: true, isCalm: true);
    await tester.pump(const Duration(milliseconds: 300));

    expect(turnOf(tester), 0);
  });

  testWidgets('the icon stops when less motion is asked for later', (
    tester,
  ) async {
    await pump(tester, isBusy: true);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);

    await pump(tester, isBusy: true, isCalm: true);
    // Never ends while the icon turns.
    await tester.pumpAndSettle();
    expect(turnOf(tester), 0);
  });
}
