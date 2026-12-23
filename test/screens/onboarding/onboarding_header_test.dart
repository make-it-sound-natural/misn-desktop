import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_header.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

import '../../widgets/control_harness.dart';

void main() {
  testWidgets('its ring is as large as the signs in the steps below', (
    tester,
  ) async {
    await pumpControl(
      tester,
      const OnboardingHeader(step: OnboardingStep.accessibility),
    );

    final header = tester.getTopLeft(find.byType(OnboardingHeader));
    final words = tester.getTopLeft(find.text('Set up Make It Sound Natural'));
    expect(words.dx - header.dx, 44 + 14);
    expect(
      find.byType(CustomPaint).last,
      paints..arc(
        rect: const Rect.fromLTRB(2.5, 2.5, 41.5, 41.5),
        strokeWidth: 5,
      ),
    );
  });

  testWidgets('shows and says how far the setup is', (tester) async {
    final semantics = tester.ensureSemantics();
    const palette = AppPalette.light;

    for (final step in OnboardingStep.values) {
      await pumpControl(tester, OnboardingHeader(step: step));
      await tester.pumpAndSettle();

      final number = step.index + 1;
      expect(find.text('$number'), findsOneWidget);
      expect(find.bySemanticsLabel('$number / 4'), findsOneWidget);
      expect(find.text('Set up Make It Sound Natural'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.text('Set up Make It Sound Natural'))
            .style!
            .color,
        [
          palette.blue.ink,
          palette.orange.ink,
          palette.purple.ink,
          palette.green.ink,
        ][step.index],
      );
    }
    semantics.dispose();
  });
}
