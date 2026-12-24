import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_metadata.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_tone_select.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

/// The top of the main screen: the name of the app, the style that the
/// shortcut pastes, and the way to Settings.
class HomeHeader extends StatelessWidget {
  /// Creates the header.
  const HomeHeader({
    required this.defaultVariant,
    required this.onDefaultVariantChanged,
    required this.onOpenSettings,
    super.key,
  });

  /// The style that the shortcut pastes.
  final CorrectionVariantKind defaultVariant;

  /// Chooses another one.
  final ValueChanged<CorrectionVariantKind> onDefaultVariantChanged;

  /// Opens Settings.
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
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
              _SettingsButton(onPressed: onOpenSettings),
            ],
          ),
        ),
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
