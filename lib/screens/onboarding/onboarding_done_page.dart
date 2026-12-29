import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_page.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_balanced.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';

/// The last step: what comes next, and the keys that change the style.
class OnboardingDonePage extends StatelessWidget {
  /// Creates the page.
  const OnboardingDonePage({
    required this.mainFocus,
    required this.onFinish,
    super.key,
  });

  /// Focus of the button that goes on.
  final FocusNode mainFocus;

  /// Ends the first run.
  final VoidCallback onFinish;

  /// The last word alone in a line of its own would look lost.
  static String _bindLastWord(String words) {
    final space = words.lastIndexOf(' ');
    return space < 0 ? words : words.replaceRange(space, space + 1, '\u00a0');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return OnboardingPage(
      title: AppBalanced(child: Text(l10n.onboardingDoneTitle)),
      // Rewriting in the window works even if both permissions were skipped.
      description: l10n.onboardingDoneDescription,
      details: [
        AppKeySentence(
          style: AppTextStyles.bodyOf(
            context,
          ).copyWith(fontSize: OnboardingMeasures.of(context).leadSize),
          capColor: AppPalette.of(context).page,
          centersCaps: true,
          parts: [
            AppKeySentencePart.words(l10n.onboardingStyleKeysLead),
            const AppKeySentencePart.keys(['⌥1']),
            AppKeySentencePart.words(l10n.onboardingStyleKeysBetween),
            const AppKeySentencePart.keys(['⌥4']),
            AppKeySentencePart.words(
              _bindLastWord(l10n.onboardingStyleKeysTail),
            ),
          ],
        ),
      ],
      mainFocus: mainFocus,
      mainAction: OnboardingAction(
        key: const Key('onboarding-complete'),
        label: l10n.onboardingComplete,
        onPressed: onFinish,
      ),
    );
  }
}
