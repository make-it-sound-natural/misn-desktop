import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations_en.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';

import '../spoken_screen.dart';
import 'onboarding_test_support.dart';

/// What VoiceOver finds in the first run.
void main() {
  /// Everything that is said, one thing after the other.
  List<String> wordsOn(WidgetTester tester) => [
    for (final it in spokenOn(tester)) it.label,
  ];

  testWidgets('every step has a title and buttons with names', (tester) async {
    final l10n = AppLocalizationsEn();
    for (final (step, title, button) in [
      (OnboardingStep.provider, 'Select text', l10n.onboardingContinue),
      (
        OnboardingStep.accessibility,
        l10n.onboardingAccessibilityTitle,
        l10n.onboardingAccessibilityGrant,
      ),
      (
        OnboardingStep.screenshotContext,
        l10n.onboardingScreenshotTitle,
        l10n.onboardingContinue,
      ),
      (
        OnboardingStep.done,
        l10n.onboardingDoneTitle,
        l10n.onboardingComplete,
      ),
    ]) {
      await pumpOnboarding(
        tester,
        FakeSetup(),
        step: step,
        isAccessSkipped: true,
        mode: ScreenshotContextMode.fullScreen,
        status: ScreenRecordingPermissionStatus.manualGrantRequired,
      );

      expect(namelessOn(tester), isEmpty, reason: '$step');
      final words = wordsOn(tester);
      printOnFailure('$step: $words');
      expect(words.first, '${step.index + 1} / 4');
      expect(words, contains(startsWith(title)));
      expect(words, contains(button));
    }
  });
}
