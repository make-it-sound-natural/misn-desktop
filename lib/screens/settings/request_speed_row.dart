import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/screens/settings/saved_choice.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';

/// Global speed preference and the provider's speed limit.
class RequestSpeedRow extends StatelessWidget {
  /// Creates the speed preference row for the selected provider and model.
  const RequestSpeedRow({
    required this.provider,
    required this.model,
    super.key,
  });

  /// Provider that will receive rewrite requests.
  final String provider;

  /// Selected model slug.
  final String model;

  Future<void> _save(RequestSpeed speed) async {
    await ShortcutService().setRequestSpeed(speed, provider: provider);
    await SettingsService().setRequestSpeed(speed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SavedChoice<RequestSpeed>(
      name: 'request speed',
      read: SettingsService().getRequestSpeed,
      save: _save,
      failure: l10n.requestSpeedSaveFailed,
      builder: (context, saved, onChosen) {
        final speed = saved ?? AppDefaults.requestSpeed;
        final isOffered = ModelCatalog.offersSpeed(provider);
        final effective = ModelCatalog.effectiveSpeed(
          provider: provider,
          requested: speed,
        );
        final note = !isOffered
            ? l10n.requestSpeedUnavailable
            : effective == speed
            ? l10n.requestSpeedDescription
            : l10n.requestSpeedRunsAt(model, _levelLabel(l10n, effective));
        return AppSettingsRow(
          title: l10n.requestSpeed,
          subtitle: note,
          isWide: true,
          trailing: KeyedSubtree(
            // The saved value just stands there as soon as it is read. Only
            // what the user chooses moves.
            key: ValueKey(saved == null),
            child: AppSegmentedControl<RequestSpeed>(
              key: const Key('apiProvider-speedPicker'),
              semanticLabel: l10n.requestSpeed,
              semanticHint: note,
              isExpanded: true,
              segments: [
                for (final speed in RequestSpeed.values)
                  AppSegment(value: speed, label: _optionLabel(l10n, speed)),
              ],
              selected: saved,
              onChanged: isOffered ? onChosen : null,
            ),
          ),
        );
      },
    );
  }
}

String _levelLabel(AppLocalizations l10n, RequestSpeed speed) =>
    switch (speed) {
      RequestSpeed.standard => l10n.requestSpeedStandard,
      RequestSpeed.fast => l10n.requestSpeedFast,
      RequestSpeed.ultrafast => l10n.requestSpeedUltrafast,
    };

String _optionLabel(AppLocalizations l10n, RequestSpeed speed) =>
    switch (speed) {
      RequestSpeed.standard => l10n.requestSpeedStandardOption,
      RequestSpeed.fast => l10n.requestSpeedFastOption,
      RequestSpeed.ultrafast => l10n.requestSpeedUltrafastOption,
    };
