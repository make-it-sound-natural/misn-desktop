import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_page.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/hosted_notice.dart';

/// The first step: how the app is used, and that it starts without an account
/// or an API key.
class OnboardingIntroPage extends StatelessWidget {
  /// Creates the page.
  const OnboardingIntroPage({
    required this.mainFocus,
    required this.onContinue,
    super.key,
    this.account,
  });

  /// Focus of the button that goes on.
  final FocusNode mainFocus;

  /// Goes on.
  final VoidCallback onContinue;

  /// Has the notice that the user accepts by going on.
  final HostedAccount? account;

  /// A word of one letter looks lost at the end of a line of the large title.
  /// It stays with the word after it.
  static String _bindShortWords(String words) => words.replaceAllMapped(
    RegExp(r' (\p{L}) ', unicode: true),
    (match) => ' ${match[1]}\u00a0',
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([account]),
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = this.account;
    final isNewGuest =
        account != null && account.guest && !account.trialStarted;
    return OnboardingPage(
      title: AppKeySentence(
        capSize: AppKeyCapSize.title,
        capColor: AppPalette.of(context).page,
        centersCaps: true,
        isBalanced: true,
        parts: [
          AppKeySentencePart.words(_bindShortWords(l10n.emptyPrimerLead)),
          AppKeySentencePart.keys(
            ShortcutFormatter.keysOf(AppDefaults.correctionShortcut),
          ),
          AppKeySentencePart.words(
            _bindShortWords(l10n.emptyPrimerRewriteTail),
          ),
        ],
      ),
      description: l10n.onboardingIntroDescription,
      details: [
        _Note(
          title: l10n.onboardingProviderTitle,
          text: l10n.onboardingProviderDescription,
          promise: isNewGuest
              ? l10n.misnTrial(AppDefaults.hostedGuestLimit)
              : null,
        ),
      ],
      mainFocus: mainFocus,
      mainAction: OnboardingAction(
        key: const Key('onboarding-continue'),
        label: l10n.onboardingContinue,
        onPressed: onContinue,
      ),
      notice: account == null ? null : HostedNotice(account: account),
    );
  }
}

/// Something to know, below a hairline.
class _Note extends StatelessWidget {
  const _Note({required this.title, required this.text, this.promise});

  final String title;
  final String text;

  /// What the user gets, in a line of its own.
  final String? promise;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: AppHueScope.of(context).solid.withValues(alpha: 0.26),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          AppParagraph(title, style: AppTextStyles.strongOf(context)),
          AppParagraph(text, style: AppTextStyles.bodyOf(context)),
          if (promise case final promise?)
            AppParagraph(promise, style: AppTextStyles.strongOf(context)),
        ],
      ),
    );
  }
}
