import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Global speed preference and the provider's speed limit.
class RequestSpeedRow extends StatefulWidget {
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

  @override
  State<RequestSpeedRow> createState() => _RequestSpeedRowState();
}

class _RequestSpeedRowState extends State<RequestSpeedRow> {
  final _settings = SettingsService();

  /// The saved speed, or null before it is known.
  RequestSpeed? _saved;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final speed = await _settings.getRequestSpeed();
    if (mounted) setState(() => _saved = speed);
  }

  Future<void> _select(RequestSpeed speed) async {
    setState(() => _isSaving = true);
    try {
      await ShortcutService().setRequestSpeed(
        speed,
        provider: widget.provider,
      );
      await _settings.setRequestSpeed(speed);
      if (mounted) setState(() => _saved = speed);
    } on Exception catch (error, stackTrace) {
      getLogger('RequestSpeedRow').warning(
        'Could not save request speed',
        error,
        stackTrace,
      );
      if (!mounted) return;
      showAppToast(
        context,
        AppLocalizations.of(context)!.requestSpeedSaveFailed,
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
    final speed = _saved ?? AppDefaults.requestSpeed;
    final isOffered = ModelCatalog.offersSpeed(widget.provider);
    final effective = ModelCatalog.effectiveSpeed(
      provider: widget.provider,
      requested: speed,
    );
    final note = !isOffered
        ? l10n.requestSpeedUnavailable
        : effective == speed
        ? l10n.requestSpeedDescription
        : l10n.requestSpeedRunsAt(widget.model, _levelLabel(l10n, effective));

    return AppSettingsRow(
      title: l10n.requestSpeed,
      subtitle: note,
      isWide: true,
      trailing: KeyedSubtree(
        // The saved value just stands there as soon as it is read. Only what
        // the user chooses moves.
        key: ValueKey(_saved == null),
        child: AppSegmentedControl<RequestSpeed>(
          key: const Key('apiProvider-speedPicker'),
          semanticLabel: l10n.requestSpeed,
          semanticHint: note,
          isExpanded: true,
          segments: [
            for (final speed in RequestSpeed.values)
              AppSegment(value: speed, label: _optionLabel(l10n, speed)),
          ],
          selected: _saved,
          onChanged: _saved == null || _isSaving || !isOffered
              ? null
              : (speed) => unawaited(_select(speed)),
        ),
      ),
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
