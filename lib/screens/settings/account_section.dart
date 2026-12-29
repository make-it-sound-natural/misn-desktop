import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/hosted_account_rows.dart';

/// The page Account: the trial of this Mac or the account of the user.
class AccountSettingsSection extends StatelessWidget {
  /// Creates the page.
  const AccountSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final account = ShortcutService().account;
    if (account == null) return const SizedBox.shrink();
    return HostedAccountRows(account: account);
  }
}
