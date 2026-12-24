import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_settings.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_dialog.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_key_dialog.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_model_dialog.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';

/// What the buttons of the page AI provider do: they ask, save, and say what
/// has happened.
class AiProviderActions {
  /// Dialogs and messages come up over the page with the given context.
  const AiProviderActions(this._context, this._settings);

  final BuildContext _context;
  final AiProviderSettings _settings;

  /// A list that could not be loaded anew is no big loss: the old one is still
  /// there.
  static const Duration _refreshErrorTime = Duration(seconds: 8);

  AppLocalizations get _l10n => AppLocalizations.of(_context)!;

  /// Shows a message, usually that something is saved, unless the user has
  /// left the page.
  void _tell(
    String Function(AppLocalizations l10n) message, {
    AppToastKind kind = AppToastKind.success,
    Duration? duration,
  }) {
    if (!_context.mounted) return;
    showAppToast(
      _context,
      message(_l10n),
      kind: kind,
      duration: duration,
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
        kind: AppToastKind.error,
        duration: _refreshErrorTime,
      );
    } else if (hasNews) {
      _tell((l10n) => l10n.modelsRefreshed, kind: AppToastKind.neutral);
    }
  }

  /// Asks for a new provider.
  Future<void> addProvider() async {
    final saved = await showProviderDialog(
      _context,
      save: (values) => _settings.saveProvider(
        name: values.name,
        baseUrl: values.baseUrl,
        key: values.key,
      ),
    );
    if (saved != null) _tell((l10n) => l10n.providerAdded);
  }

  /// Asks for other values of [provider].
  Future<void> editProvider(ProviderListing provider) async {
    final saved = await showProviderDialog(
      _context,
      old: provider,
      save: (values) => _settings.saveProvider(
        name: values.name,
        baseUrl: values.baseUrl,
        key: values.key,
        old: provider.entry,
      ),
    );
    if (saved != null) _tell((l10n) => l10n.providerUpdated);
  }

  /// Asks before [provider] is deleted.
  Future<void> deleteProvider(ProviderListing provider) async {
    final l10n = _l10n;
    final isSure = await showAppConfirmDialog(
      context: _context,
      title: l10n.deleteProviderTitle,
      message: AppParagraph(l10n.deleteProviderMessage(provider.name)),
      confirmLabel: l10n.deleteAction,
      cancelLabel: l10n.cancel,
    );
    if (!isSure) return;
    await _change(
      () => _settings.deleteProvider(provider.id),
      (l10n) => l10n.providerDeleted,
    );
  }

  /// Asks for the key of [provider], and fetches its models with a new one.
  Future<void> editKey(ProviderListing provider) async {
    final key = await showProviderKeyDialog(
      _context,
      provider: provider,
      save: (key) => _settings.saveKey(provider.id, key),
    );
    if (key == null) return;
    final result = await _settings.refreshForNewKey(provider.id);
    if (result == ModelRefresh.failed) {
      _tell(
        (l10n) => l10n.keySavedRefreshFailed(provider.name),
        kind: AppToastKind.error,
        duration: _refreshErrorTime,
      );
    } else if (key.isEmpty) {
      _tell((l10n) => l10n.apiKeyRemoved);
    } else if (result != ModelRefresh.skipped) {
      // Skipped means that the key was changed once more in the meantime.
      _tell((l10n) => l10n.apiKeySaved);
    }
  }

  /// Asks for a new model of [provider]. Without one the dialog begins with
  /// the provider of the selected model.
  Future<void> addModel([ProviderListing? provider]) async {
    final saved = await showProviderModelDialog(
      _context,
      provider: provider ?? _settings.selectedProvider,
      providers: _settings.providers,
      save: (values) => _settings.saveModel(
        provider: values.provider.id,
        slug: values.slug,
      ),
    );
    if (saved == null) return;
    _tell((l10n) => l10n.modelAddedTo(saved.provider.name));
  }

  /// Asks for another name of the [model] of [provider].
  Future<void> editModel(ProviderListing provider, LlmModelEntry model) async {
    final saved = await showProviderModelDialog(
      _context,
      provider: provider,
      oldSlug: model.slug,
      save: (values) => _settings.saveModel(
        provider: provider.id,
        slug: values.slug,
        old: model.slug,
      ),
    );
    if (saved != null) _tell((l10n) => l10n.modelUpdated);
  }

  /// Asks before [model] is deleted.
  Future<void> deleteModel(LlmModelEntry model) async {
    final l10n = _l10n;
    final isSure = await showAppConfirmDialog(
      context: _context,
      title: l10n.deleteModelTitle,
      message: NameText(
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

  /// Saves a change and says [done], or why it is not saved.
  Future<void> _change(
    Future<void> Function() save,
    String Function(AppLocalizations l10n) done,
  ) async {
    try {
      await save();
      _tell(done);
    } on PlatformException {
      _tell((l10n) => l10n.keychainUnavailable, kind: AppToastKind.error);
    } on ModelCatalogValidationException catch (error) {
      _tell(
        (l10n) =>
            l10n.catalogProblemText(error.reason, fallback: error.message),
        kind: AppToastKind.error,
      );
    }
  }
}
