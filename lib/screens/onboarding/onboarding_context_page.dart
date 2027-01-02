import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_nearby_text_option.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_page.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_screenshot_context_choice.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_balanced.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';

/// The third step: what else the AI provider may see. Everything here is
/// optional.
class OnboardingContextPage extends StatelessWidget {
  /// Creates the page.
  const OnboardingContextPage({
    required this.isAccessSkipped,
    required this.nearbyText,
    required this.screenshot,
    required this.mainFocus,
    required this.onContinue,
    required this.onSkip,
    super.key,
    this.isOwnKeyOnly = false,
  });

  /// Whether MISN can rewrite as well. It gets none of this.
  final bool isOwnKeyOnly;

  /// Whether the user goes on without Accessibility.
  final bool isAccessSkipped;

  /// The choice of the text near the field.
  final OnboardingNearbyTextOption nearbyText;

  /// The choice of the screenshot.
  final OnboardingScreenshotContextChoice screenshot;

  /// Focus of the button that goes on.
  final FocusNode mainFocus;

  /// Saves the choices and goes on.
  final VoidCallback onContinue;

  /// Goes on without any of them.
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return OnboardingPage(
      hasMuchToSay: true,
      title: AppBalanced(child: Text(l10n.onboardingScreenshotTitle)),
      description: l10n.onboardingScreenshotDescription,
      details: [
        if (isAccessSkipped) _Warning(l10n.onboardingAccessibilitySkipped),
        if (isOwnKeyOnly) AppParagraph(l10n.misnContextOwnOnly),
        nearbyText,
        screenshot,
      ],
      answer: screenshot.status,
      mainFocus: mainFocus,
      mainAction: OnboardingAction(
        key: const Key('onboarding-continue'),
        label: l10n.onboardingContinue,
        onPressed: onContinue,
      ),
      quietAction: OnboardingAction(
        key: const Key('onboarding-skip-optional'),
        label: l10n.onboardingSkipOptional,
        onPressed: onSkip,
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 12,
      children: [
        AppStateSign(
          pose: AppMarkPose.error,
          hue: AppPalette.of(context).pink,
          size: 30,
        ),
        Expanded(
          child: AppParagraph(text, style: AppTextStyles.strongOf(context)),
        ),
      ],
    );
  }
}
