import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_tone_picker.dart';

/// Settings row for the style that a shortcut pastes right away.
class DefaultVariantSettingsRow extends StatefulWidget {
  /// Creates the row of the default style.
  const DefaultVariantSettingsRow({super.key});

  @override
  State<DefaultVariantSettingsRow> createState() =>
      _DefaultVariantSettingsRowState();
}

class _DefaultVariantSettingsRowState extends State<DefaultVariantSettingsRow> {
  final _settingsService = SettingsService();
  final _shortcutService = ShortcutService();

  /// Null until the saved style is read.
  CorrectionVariantKind? _variant;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final saved = await _settingsService.getDefaultVariant();
    // A choice that was quicker than this is newer.
    if (!mounted || _variant != null) return;
    setState(() {
      _variant =
          CorrectionVariantKind.tryParseLabel(saved) ??
          CorrectionVariantKind.balanced;
    });
  }

  Future<void> _choose(CorrectionVariantKind variant) async {
    if (variant == _variant) return;
    final status = SettingsStatusScope.maybeRead(context);
    setState(() => _variant = variant);
    await _settingsService.setDefaultVariant(variant.wireValue);
    unawaited(status?.refresh());
    await _shortcutService.setDefaultVariant(variant.wireValue);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppSettingsRow(
      title: l10n.defaultVariant,
      subtitle: l10n.defaultVariantHelper,
      isWide: true,
      trailing: KeyedSubtree(
        // The saved style is chosen from the start, it is not picked while the
        // page opens.
        key: ValueKey(_variant != null),
        child: AppTonePicker(
          key: const Key('preferences-defaultVariant'),
          layout: AppTonePickerLayout.columns,
          semanticLabel: l10n.defaultVariant,
          value: _variant,
          onChanged: (variant) => unawaited(_choose(variant)),
        ),
      ),
    );
  }
}
