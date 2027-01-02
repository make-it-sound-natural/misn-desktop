import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/hosted_route_choice.dart';

/// Says what is missing before anything can be rewritten: the choice who does
/// it, or a provider.
class SetupBar extends StatelessWidget {
  /// Creates the bar.
  const SetupBar({
    required this.onConfigure,
    required this.onDismiss,
    this.account,
    super.key,
  });

  /// Opens the settings of the provider.
  final VoidCallback onConfigure;

  /// Takes the choice who rewrites. Null when a provider is missing.
  final HostedAccount? account;

  /// Closes the bar until Settings have been open.
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pink = AppPalette.of(context).pink;
    return AppHueScope(
      hue: pink,
      ground: AppGround.tint,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsetsDirectional.fromSTEB(22, 8, 8, 8),
        decoration: BoxDecoration(
          color: pink.field,
          borderRadius: BorderRadius.circular(26),
        ),
        child: switch (account) {
          final account? => HostedRouteChoice(account: account),
          null => Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  l10n.providerSetupRequired,
                  style: AppTextStyles.strongOf(
                    context,
                  ).copyWith(color: pink.ink),
                ),
              ),
              FilledButton(onPressed: onConfigure, child: Text(l10n.configure)),
              IconButton(
                onPressed: onDismiss,
                tooltip: l10n.close,
                icon: AppIcon(AppIcons.x, semanticLabel: l10n.close),
              ),
            ],
          ),
        },
      ),
    );
  }
}
