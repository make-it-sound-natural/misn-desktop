import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_switch.dart';

/// Opt-in switch that also reads nearby window text as App context.
class OnboardingNearbyTextOption extends StatelessWidget {
  /// Creates the nearby text switch row.
  const OnboardingNearbyTextOption({
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// Whether nearby text is selected.
  final bool value;

  /// Called when the user flips the switch.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // One semantics node, so a screen reader announces the label with the
    // switch state instead of reading the texts and the switch separately.
    return MergeSemantics(
      child: Row(
        spacing: 20,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppParagraph(
                  l10n.onboardingNearbyTextTitle,
                  style: AppTextStyles.strongOf(context),
                ),
                AppParagraph(
                  l10n.onboardingNearbyTextDescription,
                  style: AppTextStyles.bodyOf(context),
                ),
              ],
            ),
          ),
          AppSwitch(
            key: const Key('onboarding-nearby-text-switch'),
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
