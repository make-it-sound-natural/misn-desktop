import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/models/llm_provider_entry.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_panel.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

const double _groupTitleTopSpacing = 24;

/// Width of the two-action slot.
///
/// Two `IconButton`s at `VisualDensity.compact`: the 48pt default minus 8 in
/// each axis, so 40 apiece.
const double _optionalActionsWidth = 80;

/// Provider and model management lists below the rewrite preferences.
class ApiProviderGroups extends StatelessWidget {
  /// Uses the same catalog and selection as the model picker.
  const ApiProviderGroups({
    required this.providers,
    required this.modelsByProvider,
    required this.hasSavedKey,
    required this.selected,
    required this.latencyLabel,
    required this.editProvider,
    required this.editKey,
    required this.deleteProvider,
    required this.editModel,
    required this.deleteModel,
    required this.toggleVisibility,
    super.key,
  });

  /// Providers in display order.
  final List<LlmProviderEntry> providers;

  /// Includes hidden models so users can restore them.
  final Map<String, List<LlmModelEntry>> modelsByProvider;

  /// Whether the provider has credentials.
  final bool Function(String) hasSavedKey;

  /// Active rewrite choice.
  final ({String provider, String model}) selected;

  /// Average duration when measured.
  final String? Function(String) latencyLabel;

  /// Opens the provider editor, or adds a provider for null.
  final Future<void> Function(LlmProviderEntry?) editProvider;

  /// Opens the credential dialog.
  final Future<void> Function(LlmProviderEntry) editKey;

  /// Confirms removal of a custom provider.
  final Future<void> Function(LlmProviderEntry) deleteProvider;

  /// Opens the model editor, or adds a model for null.
  final Future<void> Function(LlmModelEntry?) editModel;

  /// Confirms removal of a custom model.
  final Future<void> Function(LlmModelEntry) deleteModel;

  /// Hides or restores the given version.
  final Future<void> Function(LlmModelEntry) toggleVisibility;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        _buildProvidersGroup(l10n),
        _buildModelsGroup(l10n),
      ],
    );
  }

  Widget _buildProvidersGroup(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GroupHeader(
          title: l10n.providersGroupTitle,
          actionLabel: l10n.addProvider,
          actionKey: const Key('apiProvider-addProvider'),
          onAction: () => unawaited(editProvider(null)),
        ),
        AppPanel(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxsPlus),
          child: Column(
            children: [
              for (var i = 0; i < providers.length; i++) ...[
                if (i > 0) const AppSettingsDivider(),
                _ProviderRow(
                  provider: providers[i],
                  hasKey: hasSavedKey(providers[i].id),
                  edit: editProvider,
                  delete: deleteProvider,
                  editKey: editKey,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModelsGroup(AppLocalizations l10n) {
    final rows = [
      for (final provider in providers)
        if (modelsByProvider[provider.id] case final models?)
          for (final model in models)
            _ModelRow(
              model: model,
              providerName: provider.displayName,
              selected: selected == (provider: provider.id, model: model.slug),
              latency: latencyLabel(model.slug),
              edit: editModel,
              delete: deleteModel,
              toggle: toggleVisibility,
              isLastVisible:
                  !model.isHidden &&
                  !ModelCatalogService.canHide(models, model),
            ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GroupHeader(
          title: l10n.modelsGroupTitle,
          extraAction: _ModelsRefreshButton(
            providers: [
              for (final provider in providers)
                if (ModelDiscovery.providers.contains(provider.id) &&
                    hasSavedKey(provider.id))
                  provider,
            ],
          ),
          actionLabel: l10n.addModel,
          actionKey: const Key('apiProvider-addModel'),
          onAction: providers.isEmpty ? null : () => unawaited(editModel(null)),
        ),
        AppPanel(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxsPlus),
          child: Column(
            children: [
              if (rows.isEmpty)
                AppSettingsRow(
                  leading: const AppSettingsRowIcon(
                    icon: Icons.memory_rounded,
                  ),
                  title: l10n.noModelsYet,
                  subtitle: l10n.noModelsYetDescription,
                )
              else
                for (final (index, row) in rows.indexed) ...[
                  if (index > 0) const AppSettingsDivider(),
                  row,
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ProviderRow extends StatelessWidget {
  const _ProviderRow({
    required this.provider,
    required this.hasKey,
    required this.edit,
    required this.delete,
    required this.editKey,
  });

  final LlmProviderEntry provider;
  final bool hasKey;
  final Future<void> Function(LlmProviderEntry) edit;
  final Future<void> Function(LlmProviderEntry) delete;
  final Future<void> Function(LlmProviderEntry) editKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final statusColors = AppStatusColors.of(context);
    final subtitleStyle = AppTextStyles.rowSubtitleOf(context);

    return AppSettingsRow(
      leading: const AppSettingsRowIcon(icon: Icons.cloud_outlined),
      title: provider.displayName,
      subtitleWidget: Text.rich(
        TextSpan(
          children: [
            if (provider.isBuiltIn)
              TextSpan(text: l10n.builtInProvider)
            else
              TextSpan(
                text: provider.baseUrl,
                style: AppTextStyles.monoDetailOf(context),
              ),
            const TextSpan(text: ' · '),
            if (hasKey)
              TextSpan(text: l10n.apiKeySet)
            else
              TextSpan(
                text: l10n.noApiKeyStatus,
                style: subtitleStyle.copyWith(color: statusColors.warning),
              ),
          ],
        ),
        style: subtitleStyle,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!provider.isBuiltIn)
            _EditDeleteActions(
              keySuffix: 'Provider-${provider.id}',
              editLabel: l10n.editProvider,
              deleteLabel: l10n.deleteProvider,
              onEdit: () => unawaited(edit(provider)),
              onDelete: () => unawaited(delete(provider)),
            )
          else
            const SizedBox(width: _optionalActionsWidth),
          IconButton(
            key: Key('apiProvider-keyButton-${provider.id}'),
            onPressed: () => unawaited(editKey(provider)),
            tooltip: hasKey ? l10n.changeApiKeyAction : l10n.setApiKeyAction,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.key_rounded,
              size: AppSizes.iconLg,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.model,
    required this.providerName,
    required this.latency,
    required this.selected,
    required this.isLastVisible,
    required this.edit,
    required this.delete,
    required this.toggle,
  });

  final LlmModelEntry model;
  final String providerName;
  final String? latency;
  final bool selected;
  final bool isLastVisible;
  final Future<void> Function(LlmModelEntry) edit;
  final Future<void> Function(LlmModelEntry) delete;
  final Future<void> Function(LlmModelEntry) toggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final origin = switch (model.origin) {
      ModelOrigin.bundled => l10n.builtInModel,
      ModelOrigin.discovered => l10n.discoveredModel,
      ModelOrigin.custom => l10n.customModel,
    };
    final latency = this.latency;
    return AppSettingsRow(
      leading: AppSettingsRowIcon(
        icon: selected ? Icons.check_rounded : Icons.memory_rounded,
      ),
      titleWidget: Row(
        children: [
          Flexible(
            child: Text(
              model.slug,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.monoOf(
                context,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (latency != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Text(
              latency,
              style: AppTextStyles.monoDetailOf(context),
            ),
          ],
        ],
      ),
      title: model.slug,
      subtitle: '$providerName · $origin',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (model.isCustom)
            _EditDeleteActions(
              keySuffix: 'Model-${model.provider}-${model.slug}',
              editLabel: l10n.editModel,
              deleteLabel: l10n.deleteModel,
              onEdit: () => unawaited(edit(model)),
              onDelete: () => unawaited(delete(model)),
            )
          else
            const SizedBox(width: _optionalActionsWidth),
          IconButton(
            key: Key('apiProvider-visibility-${model.provider}-${model.slug}'),
            onPressed: isLastVisible ? null : () => unawaited(toggle(model)),
            tooltip: isLastVisible
                ? l10n.modelVisibilityRequired
                : (model.isHidden ? l10n.showModel : l10n.hideModel),
            visualDensity: VisualDensity.compact,
            icon: Icon(
              model.isHidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: AppSizes.iconLg,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelsRefreshButton extends StatefulWidget {
  const _ModelsRefreshButton({required this.providers});
  final List<LlmProviderEntry> providers;

  @override
  State<_ModelsRefreshButton> createState() => _ModelsRefreshButtonState();
}

class _ModelsRefreshButtonState extends State<_ModelsRefreshButton> {
  bool _refreshing = false;

  Future<void> _refreshModels(ModelDiscovery discovery) async {
    setState(() => _refreshing = true);
    final providers = widget.providers;
    final results = await Future.wait(
      providers.map((provider) => discovery.refresh(provider.id, force: true)),
    );
    if (!mounted) return;
    setState(() => _refreshing = false);
    final failures = [
      for (var i = 0; i < results.length; i++)
        if (results[i] == ModelRefresh.failed) providers[i].displayName,
    ];
    final l10n = AppLocalizations.of(context)!;
    if (failures.isNotEmpty) {
      showAppToast(
        context,
        l10n.modelRefreshFailed(failures.join(l10n.providerListSeparator)),
        kind: AppToastKind.warning,
      );
    } else if (results.contains(ModelRefresh.updated)) {
      showAppToast(context, l10n.modelsRefreshed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final discovery = ModelDiscoveryScope.read(context);
    return IconButton(
      key: const Key('apiProvider-refreshModels'),
      tooltip: l10n.refreshModels,
      onPressed: _refreshing || widget.providers.isEmpty || discovery == null
          ? null
          : () => unawaited(_refreshModels(discovery)),
      icon: _refreshing
          ? const SizedBox.square(
              dimension: AppSizes.iconLg,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh_rounded, size: AppSizes.iconLg),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.actionLabel,
    required this.actionKey,
    required this.onAction,
    this.extraAction,
  });

  final String title;
  final String actionLabel;
  final Key actionKey;
  final VoidCallback? onAction;
  final Widget? extraAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxs,
        _groupTitleTopSpacing,
        0,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppTextStyles.groupTitleOf(context)),
          ),
          if (extraAction case final action?) ...[
            action,
            const SizedBox(width: AppSpacing.xs),
          ],
          OutlinedButton.icon(
            key: actionKey,
            onPressed: onAction,
            icon: const Icon(Icons.add_rounded, size: AppSizes.iconMd),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

/// Reserve the same width on built-in rows to align the trailing controls.
class _EditDeleteActions extends StatelessWidget {
  const _EditDeleteActions({
    required this.keySuffix,
    required this.editLabel,
    required this.deleteLabel,
    required this.onEdit,
    required this.onDelete,
  });

  final String keySuffix;
  final String editLabel;
  final String deleteLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      width: _optionalActionsWidth,
      child: Row(
        children: [
          IconButton(
            key: Key('apiProvider-edit$keySuffix'),
            onPressed: onEdit,
            tooltip: editLabel,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.edit_outlined,
              size: AppSizes.iconLg,
              color: color,
            ),
          ),
          IconButton(
            key: Key('apiProvider-delete$keySuffix'),
            onPressed: onDelete,
            tooltip: deleteLabel,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: AppSizes.iconLg,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
