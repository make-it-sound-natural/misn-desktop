import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_picture.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_ring.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_ripples.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_routes.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

import '../../widgets/control_harness.dart';
import 'onboarding_test_support.dart';

/// Where the ring is drawn on the sheet of the picture, and how large.
({Offset center, double scale}) ringOf(WidgetTester tester) {
  Offset? center;
  double? scale;
  expect(
    find.byType(OnboardingRing),
    paints..everything((method, arguments) {
      if (method == #translate) {
        center ??= Offset(arguments[0] as double, arguments[1] as double);
      }
      if (method == #scale) scale ??= arguments[0] as double;
      return true;
    }),
  );
  return (center: center!, scale: scale!);
}

/// How much of a part of the picture is seen.
double opacityOf(WidgetTester tester, Finder part) => tester
    .widget<Opacity>(
      find.ancestor(of: part, matching: find.byType(Opacity)).first,
    )
    .opacity;

void main() {
  const palette = AppPalette.light;

  final step = ValueNotifier(OnboardingStep.provider);
  final isOpen = ValueNotifier(false);
  final reach = ValueNotifier(0);

  setUp(() {
    step.value = OnboardingStep.provider;
    isOpen.value = false;
    reach.value = 0;
  });

  Future<void> pumpPicture(
    WidgetTester tester, {
    bool reducesMotion = false,
  }) => pumpControl(
    tester,
    ListenableBuilder(
      listenable: Listenable.merge([step, isOpen, reach]),
      builder: (context, _) => SizedBox(
        width: 600,
        height: 720,
        child: OnboardingPicture(
          step: step.value,
          isOpen: isOpen.value,
          reach: reach.value,
        ),
      ),
    ),
    reducesMotion: reducesMotion,
  );

  Future<void> goTo(
    WidgetTester tester,
    OnboardingStep next, {
    Duration time = const Duration(seconds: 2),
  }) async {
    step.value = next;
    await tester.pump();
    await pass(tester, time);
  }

  Finder waveOf(CorrectionVariantKind tone) => find.byWidgetPredicate(
    (widget) => widget is ToneWave && widget.tone == tone,
  );

  group('The ring', () {
    const places = {
      OnboardingStep.provider: (center: Offset(190, 436), scale: 11.94),
      OnboardingStep.accessibility: (center: Offset(300, 360), scale: 6.45),
      OnboardingStep.screenshotContext: (
        center: Offset(250, 360),
        scale: 3.143,
      ),
      OnboardingStep.done: (center: Offset(-14, 360), scale: 5.48),
    };

    testWidgets('travels to another place in every step', (tester) async {
      await pumpPicture(tester);
      expect(ringOf(tester), places[OnboardingStep.provider]);

      for (final next in OnboardingStep.values.skip(1)) {
        final before = places[OnboardingStep.values[next.index - 1]]!;
        final after = places[next]!;

        await goTo(tester, next, time: const Duration(milliseconds: 160));
        final between = ringOf(tester);
        expect(
          between.center.dx,
          inExclusiveRange(
            [before.center.dx, after.center.dx].reduce((a, b) => a < b ? a : b),
            [before.center.dx, after.center.dx].reduce((a, b) => a > b ? a : b),
          ),
        );

        await pass(tester, const Duration(milliseconds: 400));
        expect(ringOf(tester), after);
      }
    });

    testWidgets('is there at once with less motion', (tester) async {
      await pumpPicture(tester, reducesMotion: true);

      for (final next in OnboardingStep.values.skip(1)) {
        step.value = next;
        await tester.pump();

        expect(ringOf(tester), places[next]);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: '$next');
      }
    });
  });

  group('The waves', () {
    testWidgets('come to rest when nobody is there', (tester) async {
      final mouse = await addMouse(tester);
      isOpen.value = true;
      await pumpPicture(tester);

      for (final next in [
        OnboardingStep.provider,
        OnboardingStep.accessibility,
      ]) {
        await goTo(tester, next, time: const Duration(seconds: 9));
        expect(tester.binding.hasScheduledFrame, isTrue, reason: '$next');

        await pass(tester, const Duration(seconds: 3));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: '$next');

        await mouse.moveBy(const Offset(5, 5));
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isTrue, reason: '$next');
      }
    });

    testWidgets('flow on while the pointer moves', (tester) async {
      final mouse = await addMouse(tester);
      await pumpPicture(tester);

      for (var i = 0; i < 4; i++) {
        await pass(tester, const Duration(seconds: 6));
        await mouse.moveBy(const Offset(1, 0));
      }

      expect(tester.binding.hasScheduledFrame, isTrue);
    });

    testWidgets('get through the ring once the permission is there', (
      tester,
    ) async {
      step.value = OnboardingStep.accessibility;
      await pumpPicture(tester);
      ToneWave after() => tester.widget(waveOf(CorrectionVariantKind.balanced));

      expect(after().isRunning, isFalse);
      expect(after().amplitude, 0);
      expect(after().color, isNot(palette.blue.line));

      isOpen.value = true;
      await tester.pump();

      expect(after().isRunning, isTrue);
      expect(after().amplitude, 1);
      expect(after().color, palette.blue.line);
    });

    testWidgets('are never seen when their step is over too soon', (
      tester,
    ) async {
      await pumpPicture(tester);
      await goTo(
        tester,
        OnboardingStep.accessibility,
        time: const Duration(milliseconds: 180),
      );
      step.value = OnboardingStep.done;
      await tester.pump();

      for (var i = 0; i < 20; i++) {
        for (final tone in [
          CorrectionVariantKind.casual,
          CorrectionVariantKind.balanced,
        ]) {
          expect(opacityOf(tester, waveOf(tone).first), 0, reason: '$i, $tone');
        }
        await tester.pump(const Duration(milliseconds: 10));
      }
    });

    testWidgets('belong to the second step', (tester) async {
      await pumpPicture(tester);
      double shown() => opacityOf(tester, waveOf(CorrectionVariantKind.casual));
      expect(shown(), 0);

      await goTo(tester, OnboardingStep.accessibility);
      expect(shown(), 1);

      await goTo(tester, OnboardingStep.screenshotContext);
      expect(shown(), 0);
    });
  });

  testWidgets('every kind of context reaches one more ripple', (tester) async {
    step.value = OnboardingStep.screenshotContext;
    await pumpPicture(tester);
    final line = palette.purple.line;
    int reached() => tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(OnboardingRipples),
            matching: find.byType(Container),
          ),
        )
        .where(
          (ripple) => switch (ripple.decoration) {
            ShapeDecoration(shape: CircleBorder(:final side)) =>
              side.color == line,
            _ => false,
          },
        )
        .length;

    for (var i = 0; i <= 4; i++) {
      reach.value = i;
      await pass(tester, const Duration(milliseconds: 600));
      expect(reached(), i);
    }
  });

  group('The lines of the last step', () {
    /// How many of the four lines have left the ring.
    int lines(WidgetTester tester) {
      var count = 0;
      expect(
        find.byType(OnboardingRoutes),
        paints..everything((method, arguments) {
          if (method == #drawPath) count++;
          return true;
        }),
      );
      return count;
    }

    testWidgets('leave the ring one after another', (tester) async {
      await pumpPicture(tester);
      step.value = OnboardingStep.done;
      await tester.pump();

      final counts = <int>{};
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        counts.add(lines(tester));
      }

      expect(counts, [0, 1, 2, 3, 4]);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('are there at once when the app starts with this step', (
      tester,
    ) async {
      step.value = OnboardingStep.done;
      await pumpPicture(tester);

      expect(lines(tester), 4);
      for (final (i, tone) in [
        'Balanced',
        'Casual',
        'Formal',
        'Concise',
      ].indexed) {
        expect(find.text(tone), findsOneWidget);
        expect(find.text('⌥${i + 1}'), findsOneWidget);
      }
    });
  });

  testWidgets('screen readers pass over the picture', (tester) async {
    final semantics = tester.ensureSemantics();
    step.value = OnboardingStep.done;
    await pumpPicture(tester);

    expect(find.text('Balanced'), findsOneWidget);
    expect(find.bySemanticsLabel('Balanced'), findsNothing);
    semantics.dispose();
  });

  testWidgets('leaves no timer and no listener behind', (tester) async {
    await pumpPicture(tester);
    await tester.pumpWidget(const SizedBox());

    final mouse = await addMouse(tester);
    await mouse.moveBy(const Offset(5, 5));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
