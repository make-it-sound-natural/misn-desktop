import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/screens/settings/saved_choice.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';

/// Shared reasoning preference and the selected model's effective level.
class ReasoningEffortRow extends StatelessWidget {
  /// Creates the reasoning preference row for the selected provider and model.
  const ReasoningEffortRow({
    required this.provider,
    required this.model,
    super.key,
  });

  /// Provider that will receive rewrite requests.
  final String provider;

  /// Selected model slug.
  final String model;

  Future<void> _save(ReasoningEffort effort) async {
    await ShortcutService().setReasoningEffort(effort, provider: provider);
    await SettingsService().setReasoningEffort(effort);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final note = AppTextStyles.dimOf(context);
    return SavedChoice<ReasoningEffort>(
      name: 'reasoning effort',
      read: SettingsService().getReasoningEffort,
      save: _save,
      failure: l10n.reasoningSaveFailed,
      builder: (context, saved, onChosen) {
        final effort = saved ?? AppDefaults.reasoningEffort;
        final effective = ModelCatalog.effectiveReasoning(
          provider: provider,
          requested: effort,
        );
        return AppSettingsRow(
          title: l10n.reasoningEffort,
          subtitleWidget: Tooltip(
            message: l10n.reasoningFallback,
            verticalOffset: note.fontSize! * note.height! / 2 + 10,
            child: SizedBox(
              width: double.infinity,
              child: AppParagraph(
                effective == effort
                    ? l10n.reasoningDescription
                    : l10n.reasoningRunsAtLow(model),
              ),
            ),
          ),
          isWide: true,
          trailing: KeyedSubtree(
            // The saved value just stands there as soon as it is read. Only
            // what the user chooses moves.
            key: ValueKey(saved == null),
            child: AppSegmentedControl<ReasoningEffort>(
              key: const Key('apiProvider-reasoningPicker'),
              semanticLabel: l10n.reasoningEffort,
              semanticHint: l10n.reasoningFallback,
              isExpanded: true,
              segments: [
                for (final effort in ReasoningEffort.values)
                  AppSegment(value: effort, label: _optionLabel(l10n, effort)),
              ],
              selected: saved,
              onChanged: onChosen,
            ),
          ),
        );
      },
    );
  }
}

String _optionLabel(AppLocalizations l10n, ReasoningEffort effort) =>
    switch (effort) {
      ReasoningEffort.none => l10n.reasoningNone,
      ReasoningEffort.low => l10n.reasoningLow,
      ReasoningEffort.medium => l10n.reasoningMedium,
      ReasoningEffort.high => l10n.reasoningHigh,
    };
