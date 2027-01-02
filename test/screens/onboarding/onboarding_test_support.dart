import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_screen.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';

import '../../widgets/control_harness.dart';

/// Plays macOS and the saved settings in a test of the first run.
class FakeSetup {
  /// Whether macOS has given the Accessibility permission.
  bool hasAccess = false;

  /// What macOS says about Screen Recording.
  ScreenRecordingPermissionStatus recording =
      ScreenRecordingPermissionStatus.manualGrantRequired;

  /// What every call throws.
  Exception? error;

  /// All answers wait for it.
  Completer<void>? pause;

  /// What has been asked for or saved, the oldest call first.
  final List<String> calls = [];

  /// The progress that has been reported.
  final List<OnboardingSetupState> progress = [];

  /// How often the first run has ended.
  int endings = 0;

  Future<T> _answer<T>(String call, T Function() answer) async {
    calls.add(call);
    await pause?.future;
    if (error case final error?) throw error;
    return answer();
  }

  /// Looks for Accessibility.
  Future<bool> checkAccess() => _answer('check access', () => hasAccess);

  /// Asks macOS for Accessibility.
  Future<bool> requestAccess() => _answer('request access', () => hasAccess);

  /// Saves whether the text near the field is sent along.
  Future<void> saveContext(AccessibilityContextMode mode) =>
      _answer('save ${mode.name}', () {});

  /// Saves which screenshot is sent along, and asks for Screen Recording.
  Future<ScreenRecordingPermissionStatus> select(ScreenshotContextMode mode) =>
      _answer('request ${mode.name}', () => recording);

  /// Looks for Screen Recording.
  Future<ScreenRecordingPermissionStatus> recheck(ScreenshotContextMode mode) =>
      _answer('check ${mode.name}', () => recording);

  /// Opens System Settings.
  Future<ScreenRecordingPermissionStatus> openSettings(
    ScreenshotContextMode mode,
  ) => _answer('open settings ${mode.name}', () => recording);
}

/// Starts the first run at a [step], in a window of the size [window].
Future<void> pumpOnboarding(
  WidgetTester tester,
  FakeSetup setup, {
  OnboardingStep step = OnboardingStep.provider,
  bool isAccessSkipped = false,
  AccessibilityContextMode context = AccessibilityContextMode.field,
  ScreenshotContextMode mode = ScreenshotContextMode.off,
  ScreenRecordingPermissionStatus? status,
  Size window = const Size(1180, 720),
  double menuFontSize = 14,
  Locale locale = const Locale('en'),
  bool reducesMotion = false,
  HostedAccount? account,
}) async {
  await pumpControl(
    tester,
    AppSinglePress(
      key: UniqueKey(),
      child: OnboardingScreen(
        initialState: const OnboardingSetupState.initial().copyWith(
          lastStep: step,
          accessibilitySkipped: isAccessSkipped,
        ),
        initialAccessibilityContextMode: context,
        initialScreenshotContextMode: mode,
        initialScreenshotPermissionStatus: status,
        onStateChanged: setup.progress.add,
        onCompleted: () => setup.endings++,
        checkAccessibility: setup.checkAccess,
        requestAccessibility: setup.requestAccess,
        onScreenshotContextSelected: setup.select,
        recheckScreenshotContext: setup.recheck,
        openScreenRecordingSettings: setup.openSettings,
        onAccessibilityContextSelected: setup.saveContext,
        account: account,
      ),
    ),
    window: window,
    menuFontSize: menuFontSize,
    locale: locale,
    reducesMotion: reducesMotion,
  );
  await tester.pump();
}

/// A control of the first run.
Finder controlOf(String key) => find.byKey(Key('onboarding-$key'));

/// Lets time go by in small steps. Unlike `pumpAndSettle` it does not wait for
/// the waves in the picture to come to rest.
Future<void> pass(WidgetTester tester, Duration time) async {
  const frame = Duration(milliseconds: 20);
  for (var rest = time; rest > Duration.zero; rest -= frame) {
    await tester.pump(frame);
  }
}

/// Clicks a control and waits until the next step has come.
Future<void> click(WidgetTester tester, String key) async {
  await tester.tap(controlOf(key));
  await pass(tester, const Duration(milliseconds: 600));
}
