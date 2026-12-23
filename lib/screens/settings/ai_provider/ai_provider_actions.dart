import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_settings.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/api_provider_dialogs.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// What the buttons of the page AI provider do: they ask, save, and say what
/// has happened.
class AiProviderActions {
  /// Dialogs and messages come up over the page with the given context.
  const AiProviderActions(this._context, this._settings);

  final BuildContext _context;
  final AiProviderSettings _settings;

  static const Duration _errorTime = Duration(seconds: 8);

  AppLocalizations get _l10n => AppLocalizations.of(_context)!;

  /// Shows a message, unless the user has left the page.
  void _tell(
    String Function(AppLocalizations l10n) message, {
    bool isError = false,
  }) {
    if (!_context.mounted) return;
    showAppToast(
      _context,
      message(_l10n),
      kind: isError ? AppToastKind.error : AppToastKind.neutral,
      duration: isError ? _errorTime : null,
    );
  }

  /// Makes [selection] the model that rewrites.
  void select(ModelSelection selection) =>
      unawaited(_settings.select(selection));

  /// Fetches the models of all providers that list them.
  Future<void> refreshModels() async {
    final result = await _settings.refreshModels();
    if (result == null) return;
    final (:hasNews, :failed) = result;
    if (failed.isNotEmpty) {
      _tell(
        (l10n) =>
            l10n.modelRefreshFailed(failed.join(l10n.providerListSeparator)),
        isError: true,
      );
    } else if (hasNews) {
      _tell((l10n) => l10n.modelsRefreshed);
    }
  }

  /// Asks for a new provider.
  Future<void> addProvider() => _saveProvider(null);

  /// Asks for other values of [provider].
  Future<void> editProvider(ProviderListing provider) =>
      _saveProvider(provider);

  Future<void> _saveProvider(ProviderListing? old) async {
    ProviderDialogResult? typed;
    String? problem;
    while (true) {
      if (!_context.mounted) return;
      typed = await showProviderDialog(
        _context,
        entry: old?.entry,
        errorText: problem,
        initial: typed,
      );
      if (typed == null) return;
      try {
        await _settings.saveProvider(
          name: typed.name,
          baseUrl: typed.baseUrl,
          key: typed.apiKey,
          old: old?.entry,
        );
        _tell(
          (l10n) => old == null ? l10n.providerAdded : l10n.providerUpdated,
        );
        return;
      } on ProviderCatalogValidationException catch (error) {
        if (!_context.mounted) return;
        problem = _l10n.catalogProblemText(
          error.reason,
          fallback: error.message,
        );
      } on PlatformException {
        if (!_context.mounted) return;
        problem = _l10n.keychainUnavailable;
      }
    }
  }

  /// Asks before [provider] is deleted.
  Future<void> deleteProvider(ProviderListing provider) async {
    final l10n = _l10n;
    final isSure = await showAppConfirmDialog(
      context: _context,
      title: l10n.deleteProviderTitle,
      message: Text(l10n.deleteProviderMessage(provider.name)),
      confirmLabel: l10n.deleteAction,
      cancelLabel: l10n.cancel,
    );
    if (!isSure) return;
    try {
      await _settings.deleteProvider(provider.id);
      _tell((l10n) => l10n.providerDeleted);
    } on PlatformException {
      _tell((l10n) => l10n.keychainUnavailable, isError: true);
    }
  }

  /// Asks for the key of [provider].
  Future<void> editKey(ProviderListing provider) async {
    final key = await showProviderKeyDialog(_context, provider: provider.entry);
    if (key == null) return;
    try {
      await _settings.saveKey(provider.id, key);
    } on PlatformException {
      _tell((l10n) => l10n.keychainUnavailable, isError: true);
      return;
    }
    final result = await _settings.refreshForNewKey(provider.id);
    if (result == ModelRefresh.failed) {
      _tell(
        (l10n) => l10n.keySavedRefreshFailed(provider.name),
        isError: true,
      );
    } else if (key.isEmpty) {
      _tell((l10n) => l10n.apiKeyRemoved);
    } else if (result != ModelRefresh.skipped) {
      // Skipped means that the key was changed once more in the meantime.
      _tell((l10n) => l10n.apiKeySaved);
    }
  }

  /// Asks for a new model of [provider], or of the one that is chosen in the
  /// dialog.
  Future<void> addModel([ProviderListing? provider]) =>
      _saveModel(provider: provider?.id ?? _settings.selection.provider);

  /// Asks for another name of [model].
  Future<void> editModel(LlmModelEntry model) =>
      _saveModel(provider: model.provider, old: model.slug);

  Future<void> _saveModel({required String provider, String? old}) async {
    ModelDialogResult? typed;
    String? problem;
    while (true) {
      if (!_context.mounted) return;
      typed = await showModelDialog(
        _context,
        providers: [for (final listing in _settings.providers) listing.entry],
        initialProviderId: typed?.providerId ?? provider,
        initialSlug: typed?.slug ?? old,
        errorText: problem,
      );
      if (typed == null) return;
      final owner = typed.providerId;
      try {
        await _settings.saveModel(
          provider: old == null ? owner : provider,
          slug: typed.slug,
          old: old,
        );
        final name = _settings.providers
            .firstWhere((listing) => listing.id == owner)
            .name;
        _tell(
          (l10n) => old == null ? l10n.modelAddedTo(name) : l10n.modelUpdated,
        );
        return;
      } on ModelCatalogValidationException catch (error) {
        if (!_context.mounted) return;
        problem = _l10n.catalogProblemText(
          error.reason,
          fallback: error.message,
        );
      }
    }
  }

  /// Asks before [model] is deleted.
  Future<void> deleteModel(LlmModelEntry model) async {
    final l10n = _l10n;
    final isSure = await showAppConfirmDialog(
      context: _context,
      title: l10n.deleteModelTitle,
      message: Text(
        model.slug,
        style: AppTextStyles.sayOf(
          _context,
        ).copyWith(fontWeight: FontWeight.w500),
      ),
      confirmLabel: l10n.deleteAction,
      cancelLabel: l10n.cancel,
    );
    if (!isSure) return;
    await _change(
      () => _settings.deleteModel(model),
      (l10n) => l10n.modelDeleted,
    );
  }

  /// Hides [model] in the menu, or shows it there again.
  Future<void> toggleModel(LlmModelEntry model) => _change(
    () => _settings.toggleModel(model),
    (l10n) =>
        model.isHidden ? l10n.modelShownInPicker : l10n.modelHiddenFromPicker,
  );

  Future<void> _change(
    Future<void> Function() save,
    String Function(AppLocalizations l10n) done,
  ) async {
    try {
      await save();
      _tell(done);
    } on ModelCatalogValidationException catch (error) {
      _tell((_) => error.message, isError: true);
    }
  }
}
