import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the page at [path] of the MISN service in the browser, or says that
/// it could not.
Future<void> openHostedPage(
  BuildContext context,
  HostedAccount account,
  String path,
) async {
  const subject = HostedNotice;
  var isOpen = false;
  try {
    isOpen = await launchUrl(
      account.baseURL.resolve(path),
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException {
    // The message below tells it. The address does not belong into a log.
  }
  if (!context.mounted) return;
  if (isOpen) return dismissAppToast(subject: subject);
  showAppToast(
    context,
    AppLocalizations.of(context)!.aboutLinkOpenFailed,
    kind: AppToastKind.error,
    subject: subject,
  );
}

/// What a guest accepts by going on, with links to the documents.
class HostedNotice extends StatelessWidget {
  /// Creates the notice for the documents that [account] names.
  const HostedNotice({required this.account, super.key});

  /// Knows the documents and where they are.
  final HostedAccount account;

  /// The room beside the words of a link.
  static const double _linkPadding = 12;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget link(String name, String path, String text) => TextButton(
      key: Key(name),
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: _linkPadding),
        ),
      ),
      onPressed: account.hasEndpoint
          ? () => unawaited(openHostedPage(context, account, path))
          : null,
      child: Text(text),
    );
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppParagraph(
          account.hasTerms ? l10n.misnNotice : l10n.misnNoticePrivacy,
          style: AppTextStyles.dimOf(context),
        ),
        // The words of the links begin where the sentence begins.
        Transform.translate(
          offset: Offset(isLtr ? -_linkPadding : _linkPadding, 0),
          child: Wrap(
            children: [
              if (account.hasTerms)
                link('notice-terms', '/terms', l10n.misnTermsLink),
              link('notice-privacy', '/privacy', l10n.aboutPrivacyPolicy),
            ],
          ),
        ),
      ],
    );
  }
}
