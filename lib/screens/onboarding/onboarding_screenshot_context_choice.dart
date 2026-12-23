import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/home/appear.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_shake.dart';

/// Screenshot context mode choice with its Screen Recording status and the
/// actions that recover a missing permission.
class OnboardingScreenshotContextChoice extends StatelessWidget {
  /// Creates the Screenshot context choice.
  const OnboardingScreenshotContextChoice({
    required this.selectedMode,
    required this.status,
    required this.misses,
    required this.onModeChanged,
    required this.onCheckAgain,
    required this.onOpenSettings,
    super.key,
  });

  /// Selected mode.
  final ScreenshotContextMode selectedMode;

  /// Screen Recording status for [selectedMode], or null before Continue.
  final ScreenRecordingPermissionStatus? status;

  /// How often a check has found nothing new.
  final int misses;

  /// Called when the user picks another mode.
  final ValueChanged<ScreenshotContextMode> onModeChanged;

  /// Checks Screen Recording again.
  final VoidCallback onCheckAgain;

  /// Opens Screen Recording in System Settings.
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final statusText = _statusText(l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        ExcludeSemantics(
          child: AppParagraph(
            l10n.onboardingScreenshotModeLabel,
            style: AppTextStyles.strongOf(context),
          ),
        ),
        AppSegmentedControl<ScreenshotContextMode>(
          key: const Key('onboarding-screenshot-mode-control'),
          semanticLabel: l10n.onboardingScreenshotModeLabel,
          isCompact: false,
          segments: [
            AppSegment(
              key: const Key('onboarding-screenshot-mode-off'),
              value: ScreenshotContextMode.off,
              label: l10n.screenshotContextOff,
            ),
            AppSegment(
              key: const Key('onboarding-screenshot-mode-field-area'),
              value: ScreenshotContextMode.fieldArea,
              label: l10n.screenshotContextFieldArea,
            ),
            AppSegment(
              key: const Key('onboarding-screenshot-mode-application'),
              value: ScreenshotContextMode.activeApplication,
              label: l10n.screenshotContextApplication,
            ),
            AppSegment(
              key: const Key('onboarding-screenshot-mode-full-screen'),
              value: ScreenshotContextMode.fullScreen,
              label: l10n.screenshotContextFullScreen,
            ),
          ],
          selected: selectedMode,
          onChanged: onModeChanged,
        ),
        AppLiveRegion.status(
          message: statusText,
          child: AppShake(
            misses: misses,
            child: Appear(
              key: ValueKey(statusText),
              child: AppParagraph(
                key: const Key('onboarding-screenshot-status'),
                statusText,
                style: AppTextStyles.bodyOf(context),
              ),
            ),
          ),
        ),
        if (status?.isPending ?? false)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Appear(
                child: OutlinedButton(
                  key: const Key('onboarding-screenshot-check-again'),
                  onPressed: onCheckAgain,
                  child: Text(l10n.onboardingCheckAgain),
                ),
              ),
              // The helper window would cover the macOS prompt. Only the
              // first request can show it, and that returns
              // promptMayBeVisible, so the helper waits for the next check.
              // A check cannot tell whether the prompt is still up.
              if (status == ScreenRecordingPermissionStatus.manualGrantRequired)
                Appear(
                  child: OutlinedButton(
                    key: const Key('onboarding-screenshot-open-settings'),
                    onPressed: onOpenSettings,
                    child: Text(l10n.onboardingScreenshotOpenSettings),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  String _statusText(AppLocalizations l10n) => switch (status) {
    ScreenRecordingPermissionStatus.granted =>
      l10n.onboardingScreenshotPermissionGranted,
    ScreenRecordingPermissionStatus.unsupported =>
      l10n.onboardingScreenshotUnsupported,
    ScreenRecordingPermissionStatus.promptMayBeVisible =>
      l10n.onboardingScreenshotPermissionNeeded,
    ScreenRecordingPermissionStatus.manualGrantRequired =>
      l10n.onboardingScreenshotPermissionManual,
    null when selectedMode == ScreenshotContextMode.off =>
      l10n.onboardingScreenshotOffStatus,
    null => l10n.onboardingScreenshotModeSelected,
  };
}
