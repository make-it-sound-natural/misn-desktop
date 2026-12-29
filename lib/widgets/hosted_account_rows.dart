import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';
import 'package:make_it_sound_natural/widgets/hosted_notice.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';
import 'package:make_it_sound_natural/widgets/passing_part.dart';

/// When the quota is full again, in local time.
String hostedResetText(BuildContext context, DateTime date) {
  final material = MaterialLocalizations.of(context);
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(date),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final reset = AppLocalizations.of(context)!.misnReset;
  return '$reset ${material.formatMediumDate(date)} $time';
}

/// What the user reads about an [error] of [HostedAccount], or null when there
/// is nothing to say.
String? hostedErrorText(AppLocalizations l10n, String? error) =>
    switch (error) {
      'unauthorized' => l10n.misnSignIn,
      'unconfirmed' => l10n.misnOfflineLogout,
      'keychain' || 'deletion' => l10n.misnSessionError,
      'unavailable' || 'timeout' => l10n.misnUnavailable,
      'guest' => l10n.misnGuest,
      _ => null,
    };

/// What the user reads after a sign-in that has failed with this [error].
///
/// Nothing was rewritten, so the balance is not what the user has to check.
String hostedSignInErrorText(AppLocalizations l10n, String? error) =>
    switch (error) {
      'unavailable' || 'timeout' => l10n.misnFailed,
      _ => hostedErrorText(l10n, error) ?? l10n.misnFailed,
    };

/// Tells the last error of [account]. Takes no room without one.
class HostedErrorNote extends StatelessWidget {
  /// Creates the note.
  const HostedErrorNote({
    required this.account,
    this.isAboutSignIn = false,
    super.key,
  });

  /// Has the error.
  final HostedAccount account;

  /// Whether the user signs in here, and so reads what has gone wrong with it.
  final bool isAboutSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final message = isAboutSignIn && account.hasSignInError
        ? hostedSignInErrorText(l10n, account.error)
        : hostedErrorText(l10n, account.error) ??
              (account.deletionPending ? l10n.misnSessionError : null);
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: AppNote(message: message, hue: AppPalette.of(context).red),
    );
  }
}

/// The page of the account: who rewrites, what is left, and what the user can
/// do about it.
class HostedAccountRows extends StatelessWidget {
  /// Creates the rows for [account].
  const HostedAccountRows({required this.account, super.key});

  /// Native session projection.
  final HostedAccount account;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) => AppFocusGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HostedErrorNote(account: account, isAboutSignIn: true),
          AppSettingsRows(
            children: [
              ..._rows(context),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: _Actions(account),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  List<Widget> _rows(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (account.deletionPending) return const [];
    if (account.guest) {
      return [
        AppSettingsRow(title: l10n.misnGuestMode, subtitle: l10n.misnGuestNote),
        ?_balance(l10n),
        AppSettingsRow(
          title: l10n.misnWeekly(AppDefaults.hostedAccountLimit),
          subtitle: l10n.misnGuestLoss,
        ),
        _SignIn(account),
      ];
    }
    if (account.signedIn) {
      return [
        _Person(account),
        ?_balance(l10n, details: _limits(context, l10n)),
      ];
    }
    return [?_balance(l10n), if (account.signedOut) _SignIn(account)];
  }

  /// Null while there is no balance and nobody reads one.
  Widget? _balance(AppLocalizations l10n, {Widget? details}) {
    final (left, total) = (account.remaining, account.limit);
    final title = left != null && total != null
        ? l10n.misnRemaining(left, total)
        : account.loading
        ? l10n.misnBusy
        : null;
    if (title == null) return null;
    return AppSettingsRow(
      key: const Key('misn-remaining'),
      title: title,
      subtitleWidget: details,
    );
  }

  Widget? _limits(BuildContext context, AppLocalizations l10n) {
    final (limit, date) = (account.limit, account.resetAt);
    if (limit == null) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppParagraph(l10n.misnWeekly(limit)),
        if (date != null)
          AppParagraph(
            hostedResetText(context, date),
            key: const Key('misn-reset'),
          ),
      ],
    );
  }
}

/// Who is signed in, and the way out.
class _Person extends StatelessWidget {
  const _Person(this.account);

  final HostedAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final plan = account.plan;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: AppWrappingRow(
        words: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            // Keychain keeps no address, so it comes with the balance.
            NameText(
              account.email ?? l10n.misnManage,
              style: AppTextStyles.rowTitleOf(context),
            ),
            if (plan != null)
              Text(
                plan == 'free' ? l10n.misnFreePlan : plan,
                style: AppTextStyles.dimOf(context),
              ),
          ],
        ),
        minWordsWidth: 230 * AppTextStyles.scaleOf(context),
        spacing: 32,
        runSpacing: 14,
        trailing: [
          TextButton(
            key: const Key('misn-logout'),
            onPressed: () => unawaited(account.logout()),
            child: Text(l10n.misnLogout),
          ),
        ],
      ),
    );
  }
}

/// The way in, or the sign-in that goes on in the browser.
class _SignIn extends StatelessWidget {
  const _SignIn(this.account);

  final HostedAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PassingPart(
      key: ValueKey(account.signingIn),
      child: account.signingIn
          ? AppSettingsRow(
              title: l10n.misnWaiting,
              trailing: OutlinedButton(
                key: const Key('misn-cancel'),
                onPressed: () => unawaited(account.cancelSignIn()),
                child: Text(l10n.cancel),
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  key: const Key('misn-sign-in'),
                  onPressed: account.hasEndpoint
                      ? () => unawaited(account.signIn())
                      : null,
                  child: Text(l10n.misnGoogle),
                ),
              ),
            ),
    );
  }
}

/// The other things that the user can do in the present state.
class _Actions extends StatelessWidget {
  const _Actions(this.account);

  final HostedAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final canChoose = !account.deletionPending;
    final canRefresh =
        account.unknown ||
        (account.hosted && (account.guest || account.signedIn));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (account.deletionPending)
          FilledButton(
            onPressed: () => unawaited(account.logout()),
            child: Text(l10n.misnDelete),
          ),
        if (canChoose && !account.hosted)
          OutlinedButton(
            key: const Key('misn-use'),
            onPressed: () => unawaited(account.useHosted()),
            child: Text(l10n.misnUse),
          ),
        if (canChoose && account.mode != ProcessingMode.byok)
          OutlinedButton(
            key: const Key('misn-byok'),
            onPressed: () => unawaited(account.select(ProcessingMode.byok)),
            child: Text(l10n.misnUseOwn),
          ),
        if (canRefresh)
          TextButton(
            key: const Key('misn-refresh'),
            onPressed: () => unawaited(account.refresh()),
            child: Text(l10n.misnRefresh),
          ),
        TextButton(
          onPressed: account.hasEndpoint
              ? () => unawaited(openHostedPage(context, account, '/privacy'))
              : null,
          child: Text(l10n.aboutPrivacyPolicy),
        ),
      ],
    );
  }
}
