import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';
import 'package:make_it_sound_natural/widgets/hosted_account_rows.dart';

/// Asks who rewrites, MISN or a provider with the user's own key.
class HostedRouteChoice extends StatelessWidget {
  /// Creates the question for [account].
  const HostedRouteChoice({required this.account, super.key});

  /// Takes the answer.
  final HostedAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppFocusGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          HostedErrorNote(account: account),
          AppWrappingRow(
            words: AppParagraph(
              l10n.misnChoose,
              style: AppTextStyles.rowTitleOf(context),
            ),
            minWordsWidth: 230 * AppTextStyles.scaleOf(context),
            spacing: 8,
            runSpacing: 8,
            trailing: [
              FilledButton(
                key: const Key('misn-use'),
                onPressed: () => unawaited(account.useHosted()),
                child: Text(l10n.misnUse),
              ),
              OutlinedButton(
                key: const Key('misn-byok'),
                onPressed: () => unawaited(account.select(ProcessingMode.byok)),
                child: Text(l10n.misnUseOwn),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
