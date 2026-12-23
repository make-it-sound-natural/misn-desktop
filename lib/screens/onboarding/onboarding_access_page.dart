import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_access_controller.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_page.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_balanced.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_shake.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';

/// The second step: the Accessibility permission.
class OnboardingAccessPage extends StatelessWidget {
  /// Creates the page.
  const OnboardingAccessPage({
    required this.access,
    required this.misses,
    required this.mainFocus,
    required this.onRequest,
    required this.onCheckAgain,
    required this.onSkip,
    super.key,
  });

  /// What is known about the permission.
  final OnboardingAccess access;

  /// How often the user has looked for the permission in vain.
  final int misses;

  /// Focus of the button that asks for the permission.
  final FocusNode mainFocus;

  /// Asks macOS for the permission.
  final VoidCallback onRequest;

  /// Looks for the permission again.
  final VoidCallback onCheckAgain;

  /// Goes on without the permission.
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return OnboardingPage(
      isDone: access == OnboardingAccess.granted,
      title: AppBalanced(child: Text(l10n.onboardingAccessibilityTitle)),
      description: l10n.onboardingAccessibilityDescription,
      details: [
        AppShake(
          misses: misses,
          child: _AccessState(access: access, onCheckAgain: onCheckAgain),
        ),
      ],
      mainFocus: mainFocus,
      mainAction: OnboardingAction(
        key: const Key('onboarding-accessibility-grant'),
        label: l10n.onboardingAccessibilityGrant,
        onPressed: onRequest,
      ),
      quietAction: OnboardingAction(
        key: const Key('onboarding-accessibility-skip'),
        label: l10n.onboardingAccessibilitySkip,
        onPressed: onSkip,
      ),
    );
  }
}

/// A sign and words that say whether the permission is there.
class _AccessState extends StatelessWidget {
  const _AccessState({required this.access, required this.onCheckAgain});

  final OnboardingAccess access;
  final VoidCallback onCheckAgain;

  static const double _signSize = 44;
  static const double _gap = 14;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final texts = [
      l10n.onboardingAccessibilityMissing,
      l10n.onboardingAccessibilityStillMissing,
      l10n.onboardingAccessibilityGranted,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: _gap,
          children: [
            AppStateSign(
              pose: switch (access) {
                OnboardingAccess.missing => AppMarkPose.off,
                OnboardingAccess.stillMissing => AppMarkPose.error,
                OnboardingAccess.granted => AppMarkPose.success,
              },
              hue: AppPalette.of(context).neutral,
              size: _signSize,
            ),
            Expanded(
              child: AppLiveRegion.status(
                key: const Key('onboarding-accessibility-status'),
                message: texts[access.index],
                child: _OneOf(
                  choice: access.index,
                  texts: texts,
                  minHeight: _signSize,
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: _signSize + _gap),
          child: OnboardingFarewell(
            isGone: access == OnboardingAccess.granted,
            child: OutlinedButton(
              key: const Key('onboarding-accessibility-check-again'),
              onPressed: onCheckAgain,
              child: Text(l10n.onboardingCheckAgain),
            ),
          ),
        ),
      ],
    );
  }
}

/// One of several [texts]. It has the room that the longest of them needs and
/// stands at its bottom, so nothing around it moves when another one comes.
class _OneOf extends StatelessWidget {
  const _OneOf({
    required this.texts,
    required this.choice,
    required this.minHeight,
  });

  final List<String> texts;
  final int choice;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.strongOf(context);
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: [
          minHeight,
          for (final text in texts)
            _heightOf(context, text, style, constraints.maxWidth),
        ].reduce(math.max),
        child: AnimatedSwitcher(
          duration: AppMotion.of(context, const Duration(milliseconds: 160)),
          switchInCurve: Curves.ease,
          switchOutCurve: Curves.ease.flipped,
          transitionBuilder: AppMotion.fade,
          layoutBuilder: (current, previous) => Stack(
            alignment: AlignmentDirectional.bottomStart,
            children: [
              for (final text in previous) ExcludeSemantics(child: text),
              ?current,
            ],
          ),
          child: ConstrainedBox(
            key: ValueKey(choice),
            constraints: BoxConstraints(minHeight: minHeight),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              heightFactor: 1,
              child: AppParagraph(texts[choice], style: style),
            ),
          ),
        ),
      ),
    );
  }

  static double _heightOf(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
