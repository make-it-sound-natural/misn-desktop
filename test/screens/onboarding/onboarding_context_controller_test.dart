import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_context_controller.dart';

import 'onboarding_test_support.dart';

void main() {
  late FakeSetup setup;

  OnboardingContextController create({
    AccessibilityContextMode context = AccessibilityContextMode.field,
    ScreenshotContextMode mode = ScreenshotContextMode.off,
    ScreenRecordingPermissionStatus? status,
  }) => OnboardingContextController(
    savedContext: context,
    mode: mode,
    status: status,
    saveContext: setup.saveContext,
    select: setup.select,
    recheck: setup.recheck,
    openSettings: setup.openSettings,
  );

  setUp(() => setup = FakeSetup());

  test('goes on without a screenshot', () async {
    final controller = create();

    expect(await controller.save(), isTrue);
    expect(setup.calls, ['request off']);
    expect(controller.status, isNull);
  });

  test('goes on when macOS allows the screenshot', () async {
    setup.recording = ScreenRecordingPermissionStatus.granted;
    final controller = create()
      ..chooseMode(ScreenshotContextMode.fullScreen)
      ..chooseNearbyText(isOn: true);

    expect(await controller.save(), isTrue);
    expect(setup.calls, ['save fieldAndNearby', 'request fullScreen']);
    expect(controller.status, ScreenRecordingPermissionStatus.granted);
  });

  test('another choice has to be asked for first', () async {
    final controller = create(
      mode: ScreenshotContextMode.fullScreen,
      status: ScreenRecordingPermissionStatus.manualGrantRequired,
    )..chooseMode(ScreenshotContextMode.fieldArea);

    expect(controller.status, isNull);
    expect(await controller.save(), isFalse);
    expect(setup.calls, ['request fieldArea']);
  });

  test('saves the nearby text only when it changes', () async {
    final controller = create();
    await controller.save();
    controller.chooseNearbyText(isOn: true);
    await controller.save();
    await controller.save();
    controller.chooseNearbyText(isOn: false);
    await controller.save();

    expect(setup.calls.where((call) => call.startsWith('save')), [
      'save fieldAndNearby',
      'save field',
    ]);
  });

  test('keeps an App context that is off', () async {
    final controller = create(context: AccessibilityContextMode.off);

    await controller.save();
    await controller.skip();

    expect(setup.calls, ['request off', 'request off']);
  });

  test('skipping takes back what is saved already', () async {
    final controller = create(
      context: AccessibilityContextMode.fieldAndNearby,
      mode: ScreenshotContextMode.fullScreen,
      status: ScreenRecordingPermissionStatus.manualGrantRequired,
    );

    expect(await controller.skip(), isTrue);
    expect(controller.hasNearbyText, isFalse);
    expect(controller.mode, ScreenshotContextMode.off);
    expect(controller.status, isNull);
    expect(setup.calls, ['save field', 'request off']);
  });

  test('counts the looks that find nothing', () async {
    final controller = create()..chooseMode(ScreenshotContextMode.fullScreen);

    await controller.checkAgain();
    await controller.checkAgain();
    expect(controller.misses, 2);

    setup.recording = ScreenRecordingPermissionStatus.granted;
    await controller.checkAgain();
    expect(controller.misses, 2);
    expect(controller.status, ScreenRecordingPermissionStatus.granted);
  });

  test('opening System Settings is no failed look', () async {
    final controller = create()..chooseMode(ScreenshotContextMode.fullScreen);

    await controller.openSettings();

    expect(setup.calls, ['open settings fullScreen']);
    expect(controller.misses, 0);
    expect(
      controller.status,
      ScreenRecordingPermissionStatus.manualGrantRequired,
    );
  });

  test('saves what the user sees', () async {
    final pause = setup.pause = Completer<void>();
    final controller = create()..chooseMode(ScreenshotContextMode.fullScreen);

    final saved = controller.save();
    controller
      ..chooseMode(ScreenshotContextMode.off)
      ..chooseNearbyText(isOn: true);
    final others = [controller.save(), controller.skip()];

    expect(controller.mode, ScreenshotContextMode.fullScreen);
    expect(controller.hasNearbyText, isFalse);
    expect(await Future.wait(others), [false, false]);

    pause.complete();
    await saved;

    expect(setup.calls, ['request fullScreen']);
    controller.chooseMode(ScreenshotContextMode.off);
    expect(controller.mode, ScreenshotContextMode.off);
  });

  test('stops when the first run is gone', () async {
    final pause = setup.pause = Completer<void>();
    var changes = 0;
    final controller = create()
      ..chooseMode(ScreenshotContextMode.fullScreen)
      ..chooseNearbyText(isOn: true)
      ..addListener(() => changes++);

    final saved = controller.save();
    controller.dispose();
    pause.complete();

    expect(await saved, isFalse);
    expect(setup.calls, ['save fieldAndNearby']);
    expect(changes, 0);
  });
}
