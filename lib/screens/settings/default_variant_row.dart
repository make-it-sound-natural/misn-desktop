import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/settings/saved_choice.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_tone_picker.dart';

/// Settings row for the style that a shortcut pastes right away.
class DefaultVariantSettingsRow extends StatelessWidget {
  /// Creates the row of the default style.
  const DefaultVariantSettingsRow({super.key});

  Future<void> _save(
    CorrectionVariantKind variant,
    SettingsStatus? status,
  ) async {
    await ShortcutService().setDefaultVariant(variant);
    await SettingsService().setDefaultVariant(variant);
    unawaited(status?.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SavedChoice<CorrectionVariantKind>(
      name: 'default style',
      read: SettingsService().getDefaultVariant,
      save: (variant) => _save(variant, SettingsStatusScope.maybeRead(context)),
      failure: l10n.defaultVariantSaveFailed,
      takesEarlyChoice: true,
      builder: (context, saved, onChosen) => AppSettingsRow(
        title: l10n.defaultVariant,
        subtitle: l10n.defaultVariantHelper,
        isWide: true,
        trailing: KeyedSubtree(
          // The saved style is chosen from the start, it is not picked while
          // the page opens.
          key: ValueKey(saved != null),
          child: AppTonePicker(
            key: const Key('preferences-defaultVariant'),
            semanticLabel: l10n.defaultVariant,
            value: saved,
            onChanged: onChosen == null
                ? null
                : (variant) {
                    if (variant != saved) onChosen(variant);
                  },
          ),
        ),
      ),
    );
  }
}
