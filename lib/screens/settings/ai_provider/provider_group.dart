import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_actions.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_settings.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_model_row.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_animated_rows.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';

/// A provider with its key, and its models below. A hairline parts it from
/// what stands above.
class ProviderGroup extends StatelessWidget {
  /// Creates the group of [provider].
  const ProviderGroup({
    required this.provider,
    required this.settings,
    required this.actions,
    super.key,
  });

  /// What is shown.
  final ProviderListing provider;

  /// The selected model and the times of all models.
  final AiProviderSettings settings;

  /// What the buttons do.
  final AiProviderActions actions;

  @override
  Widget build(BuildContext context) {
    final models = provider.models;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const SizedBox(height: 18),
        _ProviderHeader(
          provider: provider,
          isSelected: settings.selection.provider == provider.id,
          actions: actions,
        ),
        const SizedBox(height: 8),
        AppAnimatedRows<LlmModelEntry>(
          items: models,
          idOf: (model) => model.slug,
          itemBuilder: (context, model, _) => ProviderModelRow(
            model: model,
            isSelected:
                settings.selection ==
                (provider: provider.id, model: model.slug),
            averageSeconds: settings.averageSecondsOf(model.slug),
            onEdit: () => unawaited(actions.editModel(provider, model)),
            onDelete: () => unawaited(actions.deleteModel(model)),
            onToggle: () => unawaited(actions.toggleModel(model)),
          ),
        ),
        if (models.isEmpty) _NoModels(provider: provider, actions: actions),
        const SizedBox(height: 14),
      ],
    );
  }
}

/// The name of a provider, the state of its key, and its buttons.
class _ProviderHeader extends StatelessWidget {
  const _ProviderHeader({
    required this.provider,
    required this.isSelected,
    required this.actions,
  });

  final ProviderListing provider;

  /// Whether its key is needed for the selected model.
  final bool isSelected;
  final AiProviderActions actions;

  /// The colour of a key that has to be set or changed, or null.
  AppHue? _alarmIn(AppPalette palette) {
    if (provider.refusal != null) return palette.red;
    final isMissing = provider.keyStatus != ApiKeyStatus.saved;
    return isSelected && isMissing ? palette.pink : null;
  }

  String _keyTextIn(AppLocalizations l10n) {
    if (provider.refusal != null) return l10n.apiKeyRejected;
    return switch (provider.keyStatus) {
      ApiKeyStatus.saved => l10n.apiKeySet,
      ApiKeyStatus.missing => l10n.noApiKeyStatus,
      ApiKeyStatus.locked => l10n.keychainUnavailable,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entry = provider.entry;
    final alarm = _alarmIn(AppPalette.of(context));
    final dim = AppTextStyles.dimOf(context);
    return AppWrappingRow(
      words: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: NameText(
              provider.name,
              style: AppTextStyles.rowTitleOf(context),
            ),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: _keyTextIn(l10n),
                  style: alarm == null
                      ? null
                      : dim.copyWith(
                          color: alarm.ink,
                          fontWeight: FontWeight.w500,
                        ),
                ),
                const TextSpan(text: '\u00A0· '),
                TextSpan(
                  text: entry.isBuiltIn
                      ? l10n.builtInProvider
                      : isolated(entry.baseUrl),
                ),
              ],
            ),
            style: dim,
          ),
        ],
      ),
      minWordsWidth: 240 * AppTextStyles.scaleOf(context),
      spacing: 16,
      runSpacing: 10,
      trailing: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!entry.isBuiltIn)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  IconButton(
                    key: Key('apiProvider-editProvider-${provider.id}'),
                    tooltip: l10n.editProvider,
                    onPressed: () => unawaited(actions.editProvider(provider)),
                    icon: AppIcon(
                      AppIcons.pen,
                      semanticLabel: '${l10n.editProvider}, ${provider.name}',
                    ),
                  ),
                  IconButton(
                    key: Key('apiProvider-deleteProvider-${provider.id}'),
                    style: AppHueScope.buttonsOf(context).riskyRound,
                    tooltip: l10n.deleteProvider,
                    onPressed: () =>
                        unawaited(actions.deleteProvider(provider)),
                    icon: AppIcon(
                      AppIcons.trash,
                      semanticLabel: '${l10n.deleteProvider}, ${provider.name}',
                    ),
                  ),
                ],
              ),
            AppHueScope(
              hue: alarm ?? AppHueScope.of(context),
              ground: AppGround.section,
              child: OutlinedButton(
                key: Key('apiProvider-keyButton-${provider.id}'),
                onPressed: provider.keyStatus == ApiKeyStatus.locked
                    ? null
                    : () => unawaited(actions.editKey(provider)),
                child: Text(
                  provider.keyStatus == ApiKeyStatus.missing
                      ? l10n.setApiKeyAction
                      : l10n.changeApiKeyAction,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Stands below a provider without models. The user can add one to an own
/// provider.
class _NoModels extends StatelessWidget {
  const _NoModels({required this.provider, required this.actions});

  final ProviderListing provider;
  final AiProviderActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(l10n.noModelsYet, style: AppTextStyles.dimOf(context)),
        if (!provider.entry.isBuiltIn)
          OutlinedButton(
            key: Key('apiProvider-addModel-${provider.id}'),
            onPressed: () => unawaited(actions.addModel(provider)),
            child: AppButtonLabel(icon: AppIcons.plus, text: l10n.addModel),
          ),
      ],
    );
  }
}
