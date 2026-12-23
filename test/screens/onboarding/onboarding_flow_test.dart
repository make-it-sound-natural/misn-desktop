import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

import '../../widgets/control_harness.dart';
import 'onboarding_test_support.dart';

/// Whether the keyboard works on the control [key].
bool hasFocus(WidgetTester tester, String key) => Focus.of(
  tester.element(
    find.descendant(of: controlOf(key), matching: find.byType(Text)),
  ),
).hasPrimaryFocus;

void main() {
  late FakeSetup setup;

  setUp(() => setup = FakeSetup());

  List<OnboardingStep> steps() => [
    for (final state in setup.progress) state.lastStep,
  ];

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await pass(tester, const Duration(milliseconds: 600));
  }

  group('With the keyboard alone', () {
    testWidgets('the focus goes along to the next step', (tester) async {
      await pumpOnboarding(tester, setup);
      expect(hasFocus(tester, 'continue'), isFalse);

      await press(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, 'continue'), isTrue);

      await press(tester, LogicalKeyboardKey.enter);
      expect(hasFocus(tester, 'accessibility-grant'), isTrue);

      await press(tester, LogicalKeyboardKey.space);
      expect(setup.calls, ['check access', 'request access']);
      expect(hasFocus(tester, 'accessibility-grant'), isTrue);

      await press(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, 'accessibility-skip'), isTrue);

      await press(tester, LogicalKeyboardKey.enter);
      expect(hasFocus(tester, 'continue'), isTrue);

      await press(tester, LogicalKeyboardKey.enter);
      expect(hasFocus(tester, 'complete'), isTrue);

      await press(tester, LogicalKeyboardKey.enter);
      expect(setup.endings, 1);
      expect(steps(), [
        OnboardingStep.accessibility,
        OnboardingStep.screenshotContext,
        OnboardingStep.done,
      ]);
    });

    testWidgets('it goes along too when the next step comes by itself', (
      tester,
    ) async {
      await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
      await press(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, 'accessibility-check-again'), isTrue);

      setup.hasAccess = true;
      await press(tester, LogicalKeyboardKey.enter);
      await pass(tester, const Duration(milliseconds: 600));

      expect(hasFocus(tester, 'continue'), isTrue);
    });

    testWidgets('a key that is held down stays in its step', (tester) async {
      await pumpOnboarding(tester, setup);
      await press(tester, LogicalKeyboardKey.tab);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);

      expect(steps(), [OnboardingStep.accessibility]);
      expect(setup.calls, ['check access']);
    });

    testWidgets('it is always on a control that can be seen', (tester) async {
      await pumpOnboarding(
        tester,
        setup,
        step: OnboardingStep.screenshotContext,
        mode: ScreenshotContextMode.fullScreen,
        status: ScreenRecordingPermissionStatus.manualGrantRequired,
        window: const Size(980, 600),
        menuFontSize: 20,
        locale: const Locale('ru'),
      );
      await pass(tester, const Duration(seconds: 1));
      final words = tester.getRect(find.byType(CustomScrollView));

      for (var i = 0; i < 14; i++) {
        await press(tester, LogicalKeyboardKey.tab);
        final focus = FocusManager.instance.primaryFocus!;
        if (focus.context!.findAncestorWidgetOfExactType<CustomScrollView>() ==
            null) {
          continue;
        }
        expect(focus.rect.top, greaterThanOrEqualTo(words.top));
        expect(focus.rect.bottom, lessThanOrEqualTo(words.bottom));
      }
    });

    testWidgets('Page Down shows the rest of the words', (tester) async {
      await pumpOnboarding(
        tester,
        setup,
        step: OnboardingStep.screenshotContext,
        isAccessSkipped: true,
        window: const Size(800, 600),
        menuFontSize: 20,
      );
      final words = Scrollable.of(
        tester.element(controlOf('screenshot-status')),
      ).position;
      expect(words.pixels, 0);
      expect(words.maxScrollExtent, greaterThan(0));

      for (var i = 0; i < 6 && !hasFocus(tester, 'continue'); i++) {
        await press(tester, LogicalKeyboardKey.tab);
      }
      words.jumpTo(0);
      await press(tester, LogicalKeyboardKey.pageDown);

      expect(words.pixels, greaterThan(100));
    });
  });

  testWidgets('takes no focus from a user who has done nothing', (
    tester,
  ) async {
    setup.hasAccess = true;
    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    await pass(tester, const Duration(milliseconds: 1400));

    expect(steps(), [OnboardingStep.screenshotContext]);
    expect(hasFocus(tester, 'continue'), isFalse);
  });

  testWidgets('a double click belongs to one step', (tester) async {
    await pumpOnboarding(tester, setup);
    final place = tester.getTopLeft(controlOf('continue')) + const Offset(9, 9);

    await clickQuickly(tester, place);

    expect(steps(), [OnboardingStep.accessibility]);
    expect(
      tester.getRect(controlOf('accessibility-grant')).contains(place),
      isTrue,
      reason: 'another button stands in the same place now',
    );
    expect(setup.calls, ['check access']);

    await tester.pump(kDoubleTapTimeout);
    await tester.tapAt(place);
    expect(setup.calls, ['check access', 'request access']);
    await pass(tester, const Duration(seconds: 1));
  });

  testWidgets('a double click ends the first run once', (tester) async {
    await pumpOnboarding(tester, setup, step: OnboardingStep.done);

    await clickQuickly(tester, tester.getCenter(controlOf('complete')));

    expect(setup.endings, 1);
  });

  testWidgets('screen readers hear what macOS has answered', (tester) async {
    List<String> said() => [
      for (final it in tester.takeAnnouncements()) it.message,
    ];
    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    await click(tester, 'accessibility-check-again');
    expect(said(), [contains('Accessibility is still missing.')]);

    await click(tester, 'accessibility-skip');
    expect(said(), isEmpty);
    await click(tester, 'screenshot-mode-full-screen');
    await click(tester, 'continue');
    expect(said(), [
      contains('Continue'),
      contains('Screen Recording'),
    ]);
  });

  testWidgets('says that the permission is there and goes on then', (
    tester,
  ) async {
    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    setup.hasAccess = true;
    await tester.tap(controlOf('accessibility-check-again'));
    await pass(tester, const Duration(milliseconds: 500));

    expect(find.text('Accessibility is granted.'), findsOneWidget);
    for (final button in ['check-again', 'grant', 'skip']) {
      expect(controlOf('accessibility-$button').hitTestable(), findsNothing);
    }
    expect(setup.progress, isEmpty);

    await pass(tester, const Duration(milliseconds: 600));

    expect(steps(), [OnboardingStep.screenshotContext]);
    expect(controlOf('accessibility-status'), findsNothing);
  });

  testWidgets('looks for the permission when the user comes back', (
    tester,
  ) async {
    Future<void> comeBack() async {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pass(tester, const Duration(milliseconds: 1400));
    }

    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    await click(tester, 'accessibility-grant');
    await comeBack();
    expect(setup.calls, ['check access', 'request access', 'check access']);
    expect(setup.progress, isEmpty);

    setup.hasAccess = true;
    await comeBack();
    expect(steps(), [OnboardingStep.screenshotContext]);

    setup.calls.clear();
    await comeBack();
    expect(setup.calls, isEmpty, reason: 'the other steps need no answer');
  });

  testWidgets('a click on Skip on the way back leaves nothing out', (
    tester,
  ) async {
    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    await click(tester, 'accessibility-grant');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    setup.hasAccess = true;

    // The click also brings the window to the front.
    final mouse = await tester.startGesture(
      tester.getCenter(controlOf('accessibility-skip')),
      kind: PointerDeviceKind.mouse,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pass(tester, const Duration(milliseconds: 100));
    await mouse.up();
    await pass(tester, const Duration(seconds: 2));

    final reached = setup.progress.single;
    expect(reached.lastStep, OnboardingStep.screenshotContext);
    expect(reached.accessibilitySkipped, isFalse);
  });

  testWidgets('an answer that comes in the next step does not end it', (
    tester,
  ) async {
    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    final pause = setup.pause = Completer<void>();
    await tester.tap(controlOf('accessibility-grant'));
    await click(tester, 'accessibility-skip');

    setup.hasAccess = true;
    pause.complete();
    await pass(tester, const Duration(seconds: 1));

    expect(steps(), [OnboardingStep.screenshotContext]);
  });

  testWidgets('an answer that comes after the end is dropped', (tester) async {
    for (final (step, button) in [
      (OnboardingStep.accessibility, 'accessibility-grant'),
      (OnboardingStep.screenshotContext, 'continue'),
      (OnboardingStep.screenshotContext, 'skip-optional'),
    ]) {
      setup.pause = null;
      await pumpOnboarding(
        tester,
        setup,
        step: step,
        mode: ScreenshotContextMode.fullScreen,
      );
      final pause = setup.pause = Completer<void>();
      await tester.tap(controlOf(button));
      await tester.pump();
      await pumpControl(tester, const SizedBox());
      pause.complete();
      await tester.pump();

      expect(tester.takeException(), isNull, reason: button);
      expect(setup.progress, isEmpty, reason: button);
    }
  });

  testWidgets('says beside the controls that a choice could not be saved', (
    tester,
  ) async {
    addTearDown(dismissAppToast);
    await pumpOnboarding(tester, setup, step: OnboardingStep.screenshotContext);
    await click(tester, 'nearby-text-switch');
    setup.error = PlatformException(code: 'broken');
    await click(tester, 'continue');

    expect(steps(), [OnboardingStep.done], reason: 'the user is not stopped');
    expect(appToastMessage.value, startsWith('Could not save App context.'));
    final message = tester.getRect(find.byType(AppToast));
    final button = tester.getRect(controlOf('complete'));
    expect(message.right, lessThan(button.left));
    expect(message.left, greaterThanOrEqualTo(0));
    expect(message.bottom, lessThan(720));
  });

  for (final (what, clicks) in [
    ('the next try is saved', ['continue']),
    ('the choice is taken back', ['nearby-text-switch', 'continue']),
    ('the step is skipped', ['skip-optional']),
  ]) {
    testWidgets('takes that message back when $what', (tester) async {
      addTearDown(dismissAppToast);
      await pumpOnboarding(
        tester,
        setup,
        step: OnboardingStep.screenshotContext,
      );
      await click(tester, 'nearby-text-switch');
      await click(tester, 'screenshot-mode-application');
      setup.error = PlatformException(code: 'broken');
      await click(tester, 'continue');
      expect(steps(), isEmpty, reason: 'Screen Recording is missing');
      expect(appToastMessage.value, startsWith('Could not save App context.'));

      setup.error = null;
      for (final button in clicks) {
        await click(tester, button);
      }

      expect(steps(), [OnboardingStep.done]);
      expect(appToastMessage.value, isNull);
    });
  }

  testWidgets('goes through all steps when nothing works', (tester) async {
    addTearDown(dismissAppToast);
    setup.error = PlatformException(code: 'broken');
    await pumpOnboarding(tester, setup);

    await click(tester, 'continue');
    await click(tester, 'accessibility-grant');
    await click(tester, 'accessibility-check-again');
    expect(
      find.textContaining('Accessibility is still missing.'),
      findsOneWidget,
    );
    await click(tester, 'accessibility-skip');

    await click(tester, 'nearby-text-switch');
    await click(tester, 'screenshot-mode-application');
    await click(tester, 'continue');
    await click(tester, 'screenshot-check-again');
    await click(tester, 'screenshot-open-settings');
    await click(tester, 'continue');
    await click(tester, 'complete');

    expect(steps(), [
      OnboardingStep.accessibility,
      OnboardingStep.screenshotContext,
      OnboardingStep.done,
    ]);
    expect(setup.endings, 1);
  });

  testWidgets('a choice waits when macOS does not allow the screenshot', (
    tester,
  ) async {
    await pumpOnboarding(tester, setup, step: OnboardingStep.screenshotContext);
    await click(tester, 'screenshot-mode-full-screen');
    await click(tester, 'continue');

    expect(setup.progress, isEmpty, reason: 'the user has to know about it');
    expect(controlOf('screenshot-open-settings'), findsOneWidget);

    await click(tester, 'continue');

    expect(steps(), [OnboardingStep.done]);
    expect(setup.progress.single.screenshotContextSkipped, isFalse);
    expect(setup.calls.last, 'check fullScreen');
  });

  testWidgets('goes on without screenshots on an old macOS', (tester) async {
    setup.recording = ScreenRecordingPermissionStatus.unsupported;
    await pumpOnboarding(tester, setup, step: OnboardingStep.screenshotContext);
    await click(tester, 'screenshot-mode-application');
    await click(tester, 'continue');

    expect(
      find.text('Screenshot context requires macOS 14 or later.'),
      findsOneWidget,
    );
    expect(controlOf('screenshot-check-again'), findsNothing);

    await click(tester, 'continue');

    expect(steps(), [OnboardingStep.done]);
  });
}
