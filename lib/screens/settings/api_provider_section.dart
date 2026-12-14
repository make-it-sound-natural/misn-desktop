import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/models/llm_provider_entry.dart';
import 'package:make_it_sound_natural/models/provider_auth_failure.dart';
import 'package:make_it_sound_natural/screens/settings/api_provider_dialogs.dart';
import 'package:make_it_sound_natural/screens/settings/api_provider_groups.dart';
import 'package:make_it_sound_natural/screens/settings/reasoning_effort_row.dart';
import 'package:make_it_sound_natural/screens/settings/request_speed_row.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/speed_tracking_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_inline_banner.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

const String _modelValueSeparator = '::';

/// Settings section for providers, their API keys, and their models.
///
/// One picker chooses the rewrite model across every provider; picking a
/// model implicitly selects its provider.
class ApiProviderSection extends StatefulWidget {
  /// Creates the AI provider settings section.
  const ApiProviderSection({super.key});

  @override
  State<ApiProviderSection> createState() => _ApiProviderSectionState();
}

class _ApiProviderSectionState extends State<ApiProviderSection> {
  final _settingsService = SettingsService();
  final _shortcutService = ShortcutService();
  final _speedTrackingService = SpeedTrackingService();
  final _providerCatalogService = ProviderCatalogService();
  late final ModelDiscovery? _discovery = ModelDiscoveryScope.read(context);

  ModelCatalogService get _modelCatalogService => ModelCatalogService(
    selection: (provider: _selectedProvider, model: _selectedModel),
  );

  List<LlmProviderEntry> _providers = [];
  Map<String, List<LlmModelEntry>> _modelsByProvider = {};
  Map<String, bool?> _hasKeyByProvider = {};
  Map<String, ({double? avg, int count})> _speedStats = {};
  String _selectedProvider = AppDefaults.apiProvider;
  String _selectedModel = AppDefaults.model;
  ProviderAuthFailure? _activeAuthFailure;

  @override
  void initState() {
    super.initState();
    _discovery?.addListener(_catalogChanged);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    await _loadSettings();
    if (!mounted) return;
    for (final id in ModelDiscovery.providers.where(_hasSavedKey)) {
      unawaited(_discovery?.refresh(id));
    }
  }

  @override
  void dispose() {
    _discovery?.removeListener(_catalogChanged);
    super.dispose();
  }

  bool _hasSavedKey(String id) => _hasKeyByProvider[id] ?? false;

  void _catalogChanged() => unawaited(_readProviderModels());

  Future<void> _readProviderModels() async {
    final catalog = _modelCatalogService;
    final models = await Future.wait(
      ModelDiscovery.providers.map(catalog.allModels),
    );
    if (!mounted) return;
    setState(() {
      _modelsByProvider.addAll(
        Map.fromIterables(ModelDiscovery.providers, models),
      );
    });
  }

  Future<void> _loadSettings() async {
    final providers = await _providerCatalogService.allProviders();
    // A refresh can finish during a Keychain round trip. Read the catalog
    // after the keys so a slow reload cannot overwrite the refreshed list.
    final keys = await Future.wait(providers.map(_hasKey));
    final speedStats = await _speedTrackingService.getAllStats();
    final storedProvider = await _settingsService.getProvider();
    final storedModel = await _settingsService.getModel();
    final catalog = ModelCatalogService(
      selection: (provider: storedProvider, model: storedModel),
    );
    final models = await Future.wait(
      providers.map((provider) => catalog.allModels(provider.id)),
    );
    final modelsByProvider = <String, List<LlmModelEntry>>{
      for (var i = 0; i < providers.length; i++) providers[i].id: models[i],
    };
    final hasKeyByProvider = <String, bool?>{
      for (var i = 0; i < providers.length; i++) providers[i].id: keys[i],
    };

    final resolved = ModelCatalogService.resolveSelection(
      provider: storedProvider,
      model: storedModel,
      models: modelsByProvider[storedProvider] ?? const [],
    );
    final resolvedProvider = resolved.provider;
    final resolvedModel = resolved.model;
    final authFailure = await _settingsService.getProviderAuthFailure(
      resolvedProvider,
    );
    if (!mounted) return;

    setState(() {
      _providers = providers;
      _modelsByProvider = modelsByProvider;
      _hasKeyByProvider = hasKeyByProvider;
      _speedStats = speedStats;
      _selectedProvider = resolvedProvider;
      _selectedModel = resolvedModel;
      _activeAuthFailure = authFailure;
    });

    if (resolvedProvider != storedProvider || resolvedModel != storedModel) {
      await _persistSelection(resolvedProvider, resolvedModel);
    }
    await _syncSelectedCustomProviderConfig();
  }

  Future<bool?> _hasKey(LlmProviderEntry provider) async {
    try {
      return await _settingsService.hasApiKey(provider.id);
    } on PlatformException catch (error) {
      getLogger(
        'ApiProviderSection',
      ).warning('Could not check provider key', error);
      return null;
    }
  }

  Future<void> _persistSelection(String provider, String model) async {
    await _settingsService.setProvider(provider);
    await _shortcutService.setProvider(provider);
    await _settingsService.setModel(model);
    await _shortcutService.setModel(provider: provider, model: model);
    // An older version retained for the previous selection can now disappear.
    _catalogChanged();
  }

  Future<void> _syncSelectedCustomProviderConfig() async {
    final provider = _providers
        .where((entry) => entry.id == _selectedProvider)
        .firstOrNull;
    if (provider == null ||
        provider.isBuiltIn ||
        _hasKeyByProvider[provider.id] == null) {
      return;
    }
    final apiKey = await _settingsService.getCustomProviderApiKey(provider.id);
    await _shortcutService.setCustomProviderConfig(
      provider: provider.id,
      baseUrl: provider.baseUrl,
      apiKey: apiKey.trim(),
    );
  }

  Future<void> _selectProviderAndModel(String providerId, String slug) async {
    final authFailure = await _settingsService.getProviderAuthFailure(
      providerId,
    );
    if (!mounted) return;
    setState(() {
      _selectedProvider = providerId;
      _selectedModel = slug;
      _activeAuthFailure = authFailure;
    });
    await _persistSelection(providerId, slug);
    await _syncSelectedCustomProviderConfig();
  }

  /// Maps a catalog rejection onto localized copy.
  ///
  /// The services throw English sentences so failures read well in logs;
  /// showing those verbatim left the other eight locales reading raw English.
  String _localizedCatalogError(
    AppLocalizations l10n,
    CatalogValidationReason reason,
    String fallback,
  ) {
    return switch (reason) {
      CatalogValidationReason.modelSlugRequired => l10n.modelSlugRequired,
      CatalogValidationReason.modelSlugDuplicate => l10n.modelSlugDuplicate,
      CatalogValidationReason.providerNameRequired => l10n.providerNameRequired,
      CatalogValidationReason.providerNameInvalid => l10n.providerNameInvalid,
      CatalogValidationReason.providerUrlRequired => l10n.providerUrlRequired,
      CatalogValidationReason.providerUrlInvalid => l10n.providerUrlInvalid,
      // Not reachable from the UI; keep the English sentence rather than
      // inventing user-facing copy for a programmer error.
      CatalogValidationReason.notMutable => fallback,
    };
  }

  Future<void> _openProviderDialog({LlmProviderEntry? entry}) async {
    var errorText = <String?>[null].first;
    ProviderDialogResult? rejected;
    while (true) {
      final result = await showProviderDialog(
        context,
        entry: entry,
        errorText: errorText,
        initial: rejected,
      );
      if (result == null || !mounted) return;

      final l10n = AppLocalizations.of(context)!;
      try {
        final saved = entry == null
            ? await _providerCatalogService.addCustomProvider(
                displayName: result.name,
                baseUrl: result.baseUrl,
              )
            : await _providerCatalogService.editCustomProvider(
                id: entry.id,
                displayName: result.name,
                baseUrl: result.baseUrl,
              );
        if (result.apiKey.isNotEmpty) {
          await _settingsService.setCustomProviderApiKey(
            saved.id,
            result.apiKey,
          );
        }
        await _loadSettings();
        if (!mounted) return;
        showAppToast(
          context,
          entry == null ? l10n.providerAdded : l10n.providerUpdated,
        );
        return;
      } on ProviderCatalogValidationException catch (e) {
        errorText = _localizedCatalogError(l10n, e.reason, e.message);
        rejected = result;
      }
    }
  }

  Future<void> _openProviderKeyDialog(LlmProviderEntry provider) async {
    final key = await showProviderKeyDialog(context, provider: provider);
    if (key == null || !mounted) return;

    final l10n = AppLocalizations.of(context)!;
    switch (provider.id) {
      case AppDefaults.openRouterProvider:
        await _settingsService.setOpenRouterApiKey(key);
      case AppDefaults.openAiProvider:
        await _settingsService.setApiKey(key);
      case AppDefaults.anthropicProvider:
        await _settingsService.setAnthropicApiKey(key);
      default:
        if (key.isEmpty) {
          await _settingsService.deleteCustomProviderApiKey(provider.id);
        } else {
          await _settingsService.setCustomProviderApiKey(provider.id, key);
        }
    }
    final refresh = ModelDiscovery.providers.contains(provider.id)
        ? _discovery?.refresh(provider.id, keyChanged: true)
        : null;
    await _settingsService.clearProviderAuthFailure(provider.id);
    await _loadSettings();
    final result = await refresh;
    if (!mounted || (result == ModelRefresh.skipped && key.isNotEmpty)) {
      return;
    }
    if (result == ModelRefresh.failed) {
      showAppToast(
        context,
        l10n.keySavedRefreshFailed(provider.displayName),
        kind: AppToastKind.warning,
      );
    } else {
      showAppToast(
        context,
        key.isEmpty ? l10n.apiKeyRemoved : l10n.apiKeySaved,
      );
    }
  }

  Future<void> _confirmDeleteProvider(LlmProviderEntry provider) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: l10n.deleteProviderTitle,
      message: Text(l10n.deleteProviderMessage(provider.displayName)),
      confirmLabel: l10n.deleteAction,
      cancelLabel: l10n.cancel,
    );
    if (!confirmed || !mounted) return;

    await _modelCatalogService.deleteProviderModels(provider.id);
    await _providerCatalogService.deleteCustomProvider(provider.id);
    await _settingsService.deleteCustomProviderApiKey(provider.id);
    await _loadSettings();
    if (!mounted) return;
    showAppToast(context, l10n.providerDeleted);
  }

  Future<void> _openModelDialog({LlmModelEntry? entry}) async {
    var errorText = <String?>[null].first;
    ModelDialogResult? rejected;
    while (true) {
      final result = await showModelDialog(
        context,
        providers: _providers,
        initialProviderId:
            rejected?.providerId ?? entry?.provider ?? _selectedProvider,
        initialSlug: rejected?.slug ?? entry?.slug,
        errorText: errorText,
      );
      if (result == null || !mounted) return;

      final l10n = AppLocalizations.of(context)!;
      if (result.slug.isEmpty) {
        errorText = l10n.modelSlugRequired;
        rejected = result;
        continue;
      }

      try {
        if (entry == null) {
          await _modelCatalogService.addCustomModel(
            provider: result.providerId,
            slug: result.slug,
          );
        } else {
          await _modelCatalogService.editCustomModel(
            provider: entry.provider,
            oldSlug: entry.slug,
            newSlug: result.slug,
          );
          if (entry.provider == _selectedProvider &&
              entry.slug == _selectedModel) {
            await _persistSelection(entry.provider, result.slug);
          }
        }
        await _loadSettings();
        if (!mounted) return;
        final providerName = _providerName(result.providerId);
        showAppToast(
          context,
          entry == null ? l10n.modelAddedTo(providerName) : l10n.modelUpdated,
        );
        return;
      } on ModelCatalogValidationException catch (e) {
        errorText = _localizedCatalogError(l10n, e.reason, e.message);
        rejected = result;
      }
    }
  }

  Future<void> _confirmDeleteModel(LlmModelEntry model) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: l10n.deleteModelTitle,
      message: Text(
        model.slug,
        style: AppTextStyles.monoOf(context),
      ),
      confirmLabel: l10n.deleteAction,
      cancelLabel: l10n.cancel,
    );
    if (!confirmed || !mounted) return;

    try {
      await _modelCatalogService.deleteCustomModel(
        provider: model.provider,
        slug: model.slug,
      );
    } on ModelCatalogValidationException catch (e) {
      if (!mounted) return;
      showAppToast(context, _localizedCatalogError(l10n, e.reason, e.message));
      return;
    }
    await _loadSettings();
    if (!mounted) return;
    showAppToast(context, l10n.modelDeleted);
  }

  Future<void> _toggleModelVisibility(LlmModelEntry model) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await _modelCatalogService.setModelHidden(
        provider: model.provider,
        slug: model.slug,
        hidden: !model.isHidden,
      );
    } on ModelCatalogValidationException catch (e) {
      if (!mounted) return;
      showAppToast(context, _localizedCatalogError(l10n, e.reason, e.message));
      return;
    }
    await _loadSettings();
    if (!mounted) return;
    showAppToast(
      context,
      model.isHidden ? l10n.modelShownInPicker : l10n.modelHiddenFromPicker,
    );
  }

  String _providerName(String providerId) {
    return _providers
            .where((entry) => entry.id == providerId)
            .firstOrNull
            ?.displayName ??
        providerId;
  }

  String? _latencyLabel(AppLocalizations l10n, String slug) {
    final stats = _speedStats[slug];
    if (stats == null || stats.count == 0 || stats.avg == null) return null;
    return l10n.latencyAvg(stats.avg!.toStringAsFixed(1));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSettingsSection(
          title: l10n.apiProvider,
          subtitle: l10n.aiProviderSectionDescription,
          children: [
            _buildModelPickerRow(l10n),
            if (_selectedModel.isNotEmpty) ...[
              const AppSettingsDivider(),
              ReasoningEffortRow(
                provider: _selectedProvider,
                model: _selectedModel,
              ),
              const AppSettingsDivider(),
              RequestSpeedRow(
                provider: _selectedProvider,
                model: _selectedModel,
              ),
            ],
          ],
        ),
        if (_activeAuthFailure != null) _buildAuthFailureNote(l10n),
        ApiProviderGroups(
          providers: _providers,
          modelsByProvider: _modelsByProvider,
          hasSavedKey: (id) => _hasKeyByProvider[id],
          selected: (provider: _selectedProvider, model: _selectedModel),
          latencyLabel: (slug) => _latencyLabel(l10n, slug),
          editProvider: (entry) => _openProviderDialog(entry: entry),
          editKey: _openProviderKeyDialog,
          deleteProvider: _confirmDeleteProvider,
          editModel: (entry) => _openModelDialog(entry: entry),
          deleteModel: _confirmDeleteModel,
          toggleVisibility: _toggleModelVisibility,
        ),
        const SizedBox(height: AppSpacing.md),
        _SectionNote(
          icon: Icons.info_outline_rounded,
          text: l10n.customProviderCompatibilityNote,
        ),
        const SizedBox(height: AppSpacing.xs),
        _SectionNote(
          icon: Icons.lock_outline_rounded,
          text: l10n.apiKeySecurityNote,
        ),
      ],
    );
  }

  Widget _buildModelPickerRow(AppLocalizations l10n) {
    final options = <AppPopupEntry<String>>[];
    for (final provider in _providers) {
      final visible = (_modelsByProvider[provider.id] ?? const [])
          .where((model) => !model.isHidden)
          .toList();
      if (visible.isEmpty) continue;

      options.add(AppPopupHeader<String>(provider.displayName));
      for (final model in visible) {
        options.add(
          AppPopupOption<String>(
            value: '${provider.id}$_modelValueSeparator${model.slug}',
            label: model.slug,
            detail: _latencyLabel(l10n, model.slug),
          ),
        );
      }
    }

    return AppSettingsRow(
      leading: const AppSettingsRowIcon(icon: Icons.memory_rounded),
      title: l10n.model,
      subtitle: l10n.modelRowDescription,
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppSizes.settingsWideControlWidth,
          maxWidth: AppSizes.settingsWideControlWidth,
        ),
        child: AppPopupSelect<String>(
          key: const Key('apiProvider-modelPicker'),
          value: _selectedModel.isEmpty
              ? null
              : '$_selectedProvider$_modelValueSeparator$_selectedModel',
          placeholder: l10n.selectModelHelper,
          enabled: options.isNotEmpty,
          options: options,
          monospaceLabels: true,
          onChanged: (value) {
            final parts = value.split(_modelValueSeparator);
            unawaited(_selectProviderAndModel(parts.first, parts.last));
          },
        ),
      ),
    );
  }

  Widget _buildAuthFailureNote(AppLocalizations l10n) {
    // The same fact renders as a full banner on the Rewrite screen; a bare
    // muted row here made one surface shout and the other whisper. The glyph
    // was also a warning icon tinted with the error token.
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: AppInlineBanner(
        icon: Icons.error_outline_rounded,
        kind: AppInlineBannerKind.error,
        message: l10n.authFailureNote(
          _activeAuthFailure!.message,
          _providerName(_selectedProvider),
        ),
      ),
    );
  }
}

class _SectionNote extends StatelessWidget {
  const _SectionNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: AppSizes.iconMd, color: tint),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.rowSubtitleOf(context).copyWith(color: tint),
          ),
        ),
      ],
    );
  }
}
