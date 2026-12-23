import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_settings.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';

/// Chooses the model that rewrites, among the models of all providers.
class ModelPickerRow extends StatelessWidget {
  /// Creates the row. [onSelected] gets the model together with its provider.
  const ModelPickerRow({
    required this.settings,
    required this.onSelected,
    super.key,
  });

  /// The models and the selected one.
  final AiProviderSettings settings;

  /// Called with another model.
  final ValueChanged<ModelSelection> onSelected;

  /// Stands between a provider and its model. No provider has it in its id,
  /// but a model may have it in its name.
  static const String _separator = '::';

  static String _valueOf(ModelSelection selection) =>
      '${selection.provider}$_separator${selection.model}';

  static ModelSelection _selectionOf(String value) {
    final end = value.indexOf(_separator);
    return (
      provider: value.substring(0, end),
      model: value.substring(end + _separator.length),
    );
  }

  List<AppPopupEntry<String>> _entriesIn(AppLocalizations l10n) => [
    for (final provider in settings.providers)
      if (provider.visibleModels.isNotEmpty) ...[
        AppPopupHeader(provider.name),
        for (final model in provider.visibleModels)
          AppPopupOption(
            value: _valueOf((provider: provider.id, model: model.slug)),
            label: model.slug,
            detail: switch (settings.averageSecondsOf(model.slug)) {
              final seconds? => l10n.averageTimeText(seconds),
              null => null,
            },
          ),
      ],
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = _entriesIn(l10n);
    final selection = settings.selection;
    return AppSettingsRow(
      title: l10n.model,
      subtitle: l10n.modelRowDescription,
      trailingWidth: 330 + 40 * AppTextStyles.scaleOf(context),
      trailing: settings.missing == MissingSetup.models
          ? null
          : AppPopupSelect<String>(
              key: const Key('apiProvider-modelPicker'),
              value: selection.model.isEmpty ? null : _valueOf(selection),
              placeholder: l10n.selectModelHelper,
              semanticLabel: l10n.model,
              enabled: entries.isNotEmpty,
              options: entries,
              onChanged: (value) => onSelected(_selectionOf(value)),
            ),
    );
  }
}
