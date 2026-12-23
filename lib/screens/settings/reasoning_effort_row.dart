import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Shared reasoning preference and the selected model's effective level.
class ReasoningEffortRow extends StatefulWidget {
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

  @override
  State<ReasoningEffortRow> createState() => _ReasoningEffortRowState();
}

class _ReasoningEffortRowState extends State<ReasoningEffortRow> {
  final _settings = SettingsService();

  /// The saved level, or null before it is known.
  ReasoningEffort? _saved;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final effort = await _settings.getReasoningEffort();
    if (mounted) setState(() => _saved = effort);
  }

  Future<void> _select(ReasoningEffort effort) async {
    setState(() => _isSaving = true);
    try {
      await ShortcutService().setReasoningEffort(
        effort,
        provider: widget.provider,
      );
      await _settings.setReasoningEffort(effort);
      if (mounted) setState(() => _saved = effort);
    } on Exception catch (error, stackTrace) {
      getLogger('ReasoningEffortRow').warning(
        'Could not save reasoning effort',
        error,
        stackTrace,
      );
      if (!mounted) return;
      showAppToast(
        context,
        AppLocalizations.of(context)!.reasoningSaveFailed,
        kind: AppToastKind.error,
        duration: const Duration(seconds: 8),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final effort = _saved ?? AppDefaults.reasoningEffort;
    final effective = ModelCatalog.effectiveReasoning(
      provider: widget.provider,
      requested: effort,
    );
    final note = AppTextStyles.dimOf(context);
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
                : l10n.reasoningRunsAtLow(widget.model),
          ),
        ),
      ),
      isWide: true,
      trailing: KeyedSubtree(
        // The saved value just stands there as soon as it is read. Only what
        // the user chooses moves.
        key: ValueKey(_saved == null),
        child: AppSegmentedControl<ReasoningEffort>(
          key: const Key('apiProvider-reasoningPicker'),
          semanticLabel: l10n.reasoningEffort,
          semanticHint: l10n.reasoningFallback,
          isExpanded: true,
          segments: [
            for (final effort in ReasoningEffort.values)
              AppSegment(value: effort, label: _optionLabel(l10n, effort)),
          ],
          selected: _saved,
          onChanged: _saved == null || _isSaving
              ? null
              : (effort) => unawaited(_select(effort)),
        ),
      ),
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
