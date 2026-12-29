import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_context_controller.dart';

import 'onboarding_test_support.dart';

void main() {
  late FakeSetup setup;
  var failures = 0;
  var turnedOff = 0;
  var dropped = 0;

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
    turnOff: () => turnedOff++,
    dropWaiting: () => dropped++,
    onSaved: () {},
    onSaveFailed: () => failures++,
  );

  setUp(() {
    setup = FakeSetup();
    failures = 0;
    turnedOff = 0;
    dropped = 0;
  });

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

  for (final refusal in [
    ScreenRecordingPermissionStatus.manualGrantRequired,
    ScreenRecordingPermissionStatus.unsupported,
  ]) {
    test('tells about ${refusal.name} once and goes on then', () async {
      setup.recording = refusal;
      final controller = create()..chooseMode(ScreenshotContextMode.fieldArea);

      expect(await controller.save(), isFalse);
      expect(controller.status, refusal);

      expect(await controller.save(), isTrue);
      expect(setup.calls, [
        'request fieldArea',
        'check fieldArea',
      ], reason: 'it looks again, but it does not ask macOS again');
    });
  }

  test('shows a mode that has turned on while it waited', () async {
    final controller = create()..chooseMode(ScreenshotContextMode.fullScreen);
    await controller.save();

    controller.turnedOn(ScreenshotContextMode.fieldArea);
    expect(
      controller.status,
      ScreenRecordingPermissionStatus.manualGrantRequired,
    );

    controller.turnedOn(ScreenshotContextMode.fullScreen);
    expect(controller.status, ScreenRecordingPermissionStatus.granted);
  });

  test('marks no mode as on that the user has not saved', () {
    final controller = create()
      ..chooseMode(ScreenshotContextMode.fullScreen)
      ..turnedOn(ScreenshotContextMode.fullScreen);

    expect(controller.status, isNull);
  });

  test('a mode that waits stops waiting with another choice', () async {
    final controller = create()..chooseMode(ScreenshotContextMode.fullScreen);
    expect(dropped, 0, reason: 'nothing waits yet');
    await controller.save();

    controller
      ..chooseMode(ScreenshotContextMode.fieldArea)
      ..chooseMode(ScreenshotContextMode.fullScreen);

    expect(dropped, 1);
    expect(turnedOff, 0);
  });

  test('only Off counts before the choices are saved', () {
    final controller = create()..chooseMode(ScreenshotContextMode.fullScreen);
    expect(turnedOff, 0);

    controller.chooseMode(ScreenshotContextMode.off);

    expect(turnedOff, 1);
    expect(setup.calls, isEmpty);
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
    expect(
      setup.calls,
      ['request off', 'save field'],
      reason: 'screenshots stop before anything is awaited',
    );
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

  test('nothing that goes wrong keeps the user here for good', () async {
    setup.error = PlatformException(code: 'broken');
    final controller = create()
      ..chooseMode(ScreenshotContextMode.fullScreen)
      ..chooseNearbyText(isOn: true);

    expect(await controller.save(), isFalse);
    expect(failures, 1);
    expect(
      controller.status,
      ScreenRecordingPermissionStatus.manualGrantRequired,
    );
    expect(await controller.save(), isTrue);
    expect(
      setup.calls,
      [
        'save fieldAndNearby',
        'request fullScreen',
        'save fieldAndNearby',
        'check fullScreen',
      ],
      reason: 'what has not been saved is saved the next time',
    );
    expect(await controller.skip(), isTrue);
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
