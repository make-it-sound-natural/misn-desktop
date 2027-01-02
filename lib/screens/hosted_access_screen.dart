import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/double_click_guard.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/hosted_account_rows.dart';
import 'package:make_it_sound_natural/widgets/hosted_notice.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

/// Says why MISN has not rewritten a text, and what the user can do about it.
///
/// The text waits in the editor below. Nothing here sends it.
class HostedAccessScreen extends StatefulWidget {
  /// Creates the page.
  const HostedAccessScreen({
    required this.account,
    required this.reason,
    required this.onUseOwnKey,
    super.key,
  });

  /// Who the user is, and the sign-in.
  final HostedAccount account;

  /// Why the last rewrite was refused. Another one can fail while the page is
  /// open.
  final ValueListenable<RewriteFailureReason> reason;

  /// Leaves for the settings of the own key.
  final VoidCallback onUseOwnKey;

  @override
  State<HostedAccessScreen> createState() => _HostedAccessScreenState();
}

enum _Page { terms, trialOver, limit, signIn, noGuests, waiting, failed }

class _HostedAccessScreenState extends State<HostedAccessScreen> {
  final _focus = FocusNode(skipTraversal: true);
  late bool _wasSigningIn = widget.account.signingIn;
  bool _isCancelling = false;

  /// Whether the last sign-in has brought no session.
  bool _hasFailed = false;
  late _Page _page = _pageNow;

  HostedAccount get _account => widget.account;

  @override
  void initState() {
    super.initState();
    _account.addListener(_accountChanged);
    widget.reason.addListener(_refused);
  }

  @override
  void dispose() {
    _account.removeListener(_accountChanged);
    widget.reason.removeListener(_refused);
    _focus.dispose();
    super.dispose();
  }

  _Page get _pageNow {
    if (_account.signingIn) return _Page.waiting;
    if (_hasFailed) return _Page.failed;
    final reason = widget.reason.value;
    if (reason == RewriteFailureReason.misnTerms) return _Page.terms;
    // Without a trial there is none to be used up or to be lost.
    if (_account.signedOut) return _Page.signIn;
    return switch (reason) {
      RewriteFailureReason.misnQuota when _account.signedIn => _Page.limit,
      RewriteFailureReason.misnQuota => _Page.trialOver,
      RewriteFailureReason.misnGuest => _Page.noGuests,
      _ => _Page.signIn,
    };
  }

  void _accountChanged() {
    final isSigningIn = _account.signingIn;
    if (isSigningIn) {
      _hasFailed = false;
    } else if (_wasSigningIn) {
      _hasFailed = !_isCancelling && !_account.signedIn;
    }
    _wasSigningIn = isSigningIn;
    _turn();
  }

  void _refused() {
    _hasFailed = false;
    _turn();
  }

  void _turn() {
    final page = _pageNow;
    if (page != _page) {
      DoubleClickGuard.screenChanges();
      // The button that had the focus may be gone, and Escape has to work on.
      _focus.requestFocus();
    }
    setState(() => _page = page);
  }

  Future<void> _cancel() async {
    if (_isCancelling) return;
    _isCancelling = true;
    await _account.cancelSignIn();
    _isCancelling = false;
  }

  void _close() => unawaited(Navigator.maybePop(context));

  void _accept() {
    unawaited(_account.acceptNotice());
    _close();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_page == _Page.waiting) {
      unawaited(_cancel());
    } else {
      _close();
    }
    return KeyEventResult.handled;
  }

  String _titleIn(AppLocalizations l10n) => switch (_page) {
    _Page.terms => l10n.misnNoticeTitle,
    _Page.trialOver => l10n.misnGuestLimitTitle(AppDefaults.hostedAccountLimit),
    _Page.limit => l10n.misnAccountLimitTitle,
    _Page.signIn => l10n.misnSignInTitle,
    _Page.noGuests => l10n.misnGuest,
    _Page.waiting => l10n.misnWaiting,
    _Page.failed => l10n.misnFailedTitle,
  };

  /// Null for the notice, which has links as well.
  String? _textIn(AppLocalizations l10n) => switch (_page) {
    _Page.terms => null,
    _Page.trialOver => l10n.misnGuestLimit(AppDefaults.hostedAccountLimit),
    _Page.limit => switch (_account.resetAt) {
      final date? => hostedResetText(context, date),
      null => l10n.misnQuota,
    },
    _Page.signIn => l10n.misnSignInNote,
    _Page.noGuests => l10n.misnGuestLoss,
    _Page.waiting => l10n.misnWaitingNote,
    _Page.failed => hostedSignInErrorText(
      l10n,
      _account.signInError ?? _account.error,
    ),
  };

  List<Widget> _buttonsIn(AppLocalizations l10n) {
    if (_page == _Page.waiting) {
      return [
        OutlinedButton(
          key: const Key('access-cancel'),
          onPressed: () => unawaited(_cancel()),
          child: Text(l10n.cancel),
        ),
      ];
    }
    return [
      if (_page == _Page.terms)
        FilledButton(
          key: const Key('access-continue'),
          onPressed: _accept,
          child: Text(l10n.onboardingContinue),
        )
      else ...[
        if (_page != _Page.limit)
          FilledButton(
            key: const Key('access-sign-in'),
            onPressed: _account.hasEndpoint
                ? () => unawaited(
                    _account.signIn(browserText: l10n.misnReturn),
                  )
                : null,
            child: Text(_page == _Page.failed ? l10n.retry : l10n.misnGoogle),
          ),
        OutlinedButton(
          key: const Key('access-byok'),
          onPressed: widget.onUseOwnKey,
          child: Text(l10n.misnUseOwn),
        ),
      ],
      TextButton(
        key: const Key('access-back'),
        onPressed: _close,
        child: Text(l10n.misnBack),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = _titleIn(l10n);
    final text = _textIn(l10n);
    return Scaffold(
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: AppHueScope(
          hue: AppPalette.of(context).blue,
          child: AppFocusGroup(
            child: Column(
              children: [
                const WindowDragArea(
                  child: SizedBox(
                    width: double.infinity,
                    height: WindowDragArea.buttonsHeight,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: AppScrollView(
                      padding: const EdgeInsets.fromLTRB(40, 8, 40, 40),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 520 * AppTextStyles.scaleOf(context),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: AppStateSign(
                                pose: switch (_page) {
                                  _Page.waiting => AppMarkPose.running,
                                  _Page.failed => AppMarkPose.error,
                                  _ => AppMarkPose.rest,
                                },
                                size: 88,
                              ),
                            ),
                            const SizedBox(height: 20),
                            AppLiveRegion.alert(
                              message: title,
                              child: Semantics(
                                header: true,
                                child: AppParagraph(
                                  title,
                                  style: AppTextStyles.pageTitleOf(context),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (text == null)
                              HostedNotice(account: _account)
                            else ...[
                              AppParagraph(
                                text,
                                style: AppTextStyles.sayOf(context),
                              ),
                              const SizedBox(height: 8),
                              AppParagraph(
                                l10n.misnDraftKept,
                                style: AppTextStyles.dimOf(context),
                              ),
                            ],
                            const SizedBox(height: 24),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: _buttonsIn(l10n),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
