import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_metadata.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/app_tone_select.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

/// The top of the main screen: the name of the app, the style that the
/// shortcut pastes, the balance of MISN, and the way to Settings.
class HomeHeader extends StatelessWidget {
  /// Creates the header.
  const HomeHeader({
    required this.defaultVariant,
    required this.onDefaultVariantChanged,
    required this.onOpenSettings,
    super.key,
    this.account,
    this.onOpenAccount,
  });

  /// The style that the shortcut pastes.
  final CorrectionVariantKind defaultVariant;

  /// Chooses another one.
  final ValueChanged<CorrectionVariantKind> onDefaultVariantChanged;

  /// Opens Settings.
  final VoidCallback onOpenSettings;

  /// Whose balance is shown while MISN rewrites.
  final HostedAccount? account;

  /// Opens the page of the account.
  final VoidCallback? onOpenAccount;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([account]),
    builder: (context, _) => _bar(context),
  );

  Widget _bar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return WindowDragArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          // The lights of the window stand on the left, also when the text
          // runs from the right.
          padding: const EdgeInsets.fromLTRB(88, 6, 20, 10),
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: Text(
                  AppMetadata.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.rowTitleOf(context),
                ),
              ),
              Text(
                l10n.autoApplyVariant,
                style: AppTextStyles.dimOf(context),
              ),
              AppToneSelect(
                key: const Key('rewrite-auto-apply'),
                value: defaultVariant,
                onChanged: onDefaultVariantChanged,
              ),
              if (account case final account? when account.hosted)
                _AccountButton(account: account, onPressed: onOpenAccount),
              _SettingsButton(onPressed: onOpenSettings),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who rewrites through MISN and what is left.
class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.account, required this.onPressed});

  static const double _signSize = 22;

  final HostedAccount account;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (left, total) = (account.remaining, account.limit);
    final balance = left == null || total == null
        ? null
        : account.guest
        ? l10n.misnGuestCount(left, total)
        : l10n.misnCount(left, total);
    final words = account.signedOut
        ? l10n.misnEnter
        : balance ?? l10n.misnManage;
    return AppLiveRegion.status(
      message: balance,
      child: OutlinedButton(
        key: const Key('home-account'),
        onPressed: onPressed,
        child: account.loading
            ? Semantics(
                label: l10n.misnBusy,
                child: const AppStateSign(
                  pose: AppMarkPose.running,
                  size: _signSize,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (account.signedIn)
                    Semantics(
                      label: balance == null ? null : l10n.misnManage,
                      child: _Initial(account.initial, size: _signSize),
                    ),
                  Text(words, maxLines: 1),
                ],
              ),
      ),
    );
  }
}

/// The first letter of the address, in place of a picture.
class _Initial extends StatelessWidget {
  const _Initial(this.letter, {required this.size});

  final String? letter;
  final double size;

  @override
  Widget build(BuildContext context) {
    final blue = AppPalette.of(context).blue;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          shape: const CircleBorder(),
          color: blue.solid,
        ),
        child: switch (letter) {
          final letter? => Text(
            letter,
            textScaler: TextScaler.noScaling,
            style: AppTextStyles.smallOf(context).copyWith(
              color: blue.onSolid,
              fontSize: size * 0.55,
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
          null => AppIcon(
            AppIcons.person,
            size: size * 0.65,
            color: blue.onSolid,
          ),
        },
      ),
    );
  }
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final name = AppLocalizations.of(context)!.settings;
    final tips = TooltipTheme.of(context);
    // From left to right the button stands at the edge of the window, where a
    // tip has no room in the middle below it. So it ends with the button.
    final isAtEdge = Directionality.of(context) == TextDirection.ltr;
    return TooltipTheme(
      data: isAtEdge
          ? tips.copyWith(
              margin: const EdgeInsets.only(right: 14),
              constraints: tips.constraints?.copyWith(minWidth: 56),
            )
          : tips,
      child: IconButton(
        key: const Key('home-openSettings'),
        onPressed: onPressed,
        tooltip: name,
        style: AppHueScope.buttonsOf(context).softRound,
        icon: AppIcon(AppIcons.gear, semanticLabel: name),
      ),
    );
  }
}
