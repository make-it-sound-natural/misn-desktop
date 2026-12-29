import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/provider_auth_failure.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for managing application settings persistence.
class SettingsService {
  static final Logger _log = getLogger('SettingsService');
  static const _legacyPreview = 'google/gemini-3-flash-preview';

  // Schema version for settings migration
  static const int _currentSchemaVersion = 5;
  static const String _schemaVersionKey = 'settings_schema_version';

  static const String _apiKeyKey = 'openai_api_key';
  static const String _providerKey = 'api_provider';
  static const String _openRouterApiKeyKey = 'openrouter_api_key';
  static const String _customPromptKey = 'custom_prompt';
  static const String _contextKey = 'user_context';
  static const String _reasoningEffortKey = 'reasoning_effort';
  static const String _requestSpeedKey = 'request_speed';
  static const String _modelKey = 'openai_model';
  static const String _shortcutKey = 'app_shortcut';
  static const String _shortcutReplaceKey = 'app_shortcut_replace';
  static const String _shortcutAppendKey = 'app_shortcut_append';
  static const String _defaultVariantKey = 'default_variant';
  static const String _screenshotContextModeKey = 'screenshot_context_mode';
  static const String _sourceFieldShareKey = 'rewrite_source_field_share';
  static const String _pendingScreenshotContextModeKey =
      'pending_screenshot_context_mode';
  static const String _accessibilityContextModeKey =
      'accessibility_context_mode';
  static const String _appearancePreferencesKey =
      AppDefaults.appearancePreferencesKey;
  static const String _providerAuthFailurePrefix = 'provider_auth_failure_';

  static const MethodChannel _channel = MethodChannel(
    MethodChannelMethods.channelName,
  );

  static final StreamController<void> _authFailureChanges =
      StreamController.broadcast();

  /// Emits when a provider has refused its key, and when that is over. It
  /// happens at the end of a rewrite, whatever screen is open.
  static Stream<void> get authFailureChanges => _authFailureChanges.stream;

  /// Remember the pre-upgrade choice before onboarding or catalog writes.
  Future<ProcessingMode> initialProcessingMode() async {
    final prefs = await SharedPreferences.getInstance();
    const key = 'processing_mode';
    final stored = prefs.getString(key);
    if (stored != null) {
      return ProcessingMode.values.asNameMap()[stored] ??
          ProcessingMode.undecided;
    }
    final legacy =
        (prefs.getBool(OnboardingService.completedKey) ?? false) ||
        prefs.containsKey(_providerKey) ||
        prefs.containsKey(_modelKey) ||
        !await TargetProfileService().isSelectionRequired() ||
        await _hasLegacyRouterKey(prefs);
    final initial = legacy ? ProcessingMode.byok : ProcessingMode.undecided;
    await prefs.setString(key, initial.name);
    return initial;
  }

  Future<bool> _hasLegacyRouterKey(SharedPreferences prefs) async =>
      !prefs.containsKey(_providerKey) &&
      !prefs.containsKey(_modelKey) &&
      (prefs.getInt(_schemaVersionKey) ?? 0) > 0 &&
      await hasApiKey(AppDefaults.openRouterProvider);

  /// Migrates settings schema if needed.
  /// Call this on app startup before accessing settings.
  Future<void> migrateIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    final storedVersion = prefs.getInt(_schemaVersionKey) ?? 0;

    if (storedVersion < _currentSchemaVersion) {
      try {
        await _runMigrations(prefs, storedVersion);
      } on PlatformException catch (error) {
        // A locked Keychain should not prevent launch. Leave the schema
        // version unchanged so the implicit selection can be retried.
        if (error.code != 'KEYCHAIN_ERROR') rethrow;
        _log.warning(
          'Deferred settings migration because Keychain is unavailable',
          error,
        );
        return;
      }
      await prefs.setInt(_schemaVersionKey, _currentSchemaVersion);
    }
  }

  /// Run migrations from old version to current version.
  Future<void> _runMigrations(
    SharedPreferences prefs,
    int fromVersion,
  ) async {
    // Migration v0 -> v1: Initial schema (no changes needed)
    // This establishes the baseline for future migrations.

    // Migration v1 -> v2: seed the App context mode. Users who already sent
    // screenshots consented to sharing visible screen content, so they get the
    // nearby-text mode; everyone else, fresh installs included, starts with
    // the field text only.
    if (fromVersion < 2 && !prefs.containsKey(_accessibilityContextModeKey)) {
      final screenshotMode = ScreenshotContextMode.fromValue(
        prefs.getString(_screenshotContextModeKey),
      );
      final pendingScreenshotMode = ScreenshotContextMode.fromValue(
        prefs.getString(_pendingScreenshotContextModeKey),
      );
      final usesScreenshotContext =
          screenshotMode != ScreenshotContextMode.off ||
          pendingScreenshotMode != ScreenshotContextMode.off;
      final mode = usesScreenshotContext
          ? AccessibilityContextMode.fieldAndNearby
          : AccessibilityContextMode.field;
      await prefs.setString(_accessibilityContextModeKey, mode.value);
    }

    // Migration v2 -> v3: OpenAI requests always went out with the priority
    // tier, now called fast. OpenAI installs keep it; everyone else, fresh
    // installs included (no provider saved yet), starts at standard.
    if (fromVersion < 3 &&
        !prefs.containsKey(_requestSpeedKey) &&
        prefs.getString(_providerKey) == AppDefaults.openAiProvider) {
      await prefs.setString(_requestSpeedKey, RequestSpeed.fast.name);
    }

    // Migration v3 -> v4: preserve the former OpenRouter selection. Gemini
    // becomes a removable custom model only when selected. Discard stale
    // visibility flags so adding it later doesn't create an invisible model.
    if (fromVersion < 4) {
      await _preserveOpenRouterSelection(prefs);
    }

    // Migration v4 -> v5: the share of the source text was a height. It is a
    // width now and has a key of its own.
    if (fromVersion < 5) await prefs.remove('rewrite_source_editor_share');
  }

  Future<void> _preserveOpenRouterSelection(
    SharedPreferences prefs,
  ) async {
    const provider = AppDefaults.openRouterProvider;
    const catalog = ModelCatalogService();
    final savedProvider = prefs.getString(_providerKey);
    final savedModel = prefs.getString(_modelKey);
    final custom = await catalog.customSlugs(provider);
    if (!custom.contains(_legacyPreview)) {
      await catalog.forgetHiddenSlugs(
        provider: provider,
        slugs: {_legacyPreview},
      );
    }
    // Older pickers saved just the model. Users who kept both defaults
    // could have only a key. A key alone means nothing on a fresh install.
    final model = _legacyOpenRouterModel(
      provider: savedProvider,
      model: savedModel,
      custom: custom,
      hasLegacyKey: await _hasLegacyRouterKey(prefs),
    );
    if (model == null) return;
    if (!custom.contains(model)) {
      await catalog.addCustomModel(provider: provider, slug: model);
      _log.info(
        'Preserved the selected Gemini preview as a custom OpenRouter model',
      );
    }
    if (savedProvider == null) await setProvider(provider);
    if (savedModel == null) await setModel(model);
  }

  static String? _legacyOpenRouterModel({
    required String? provider,
    required String? model,
    required Set<String> custom,
    required bool hasLegacyKey,
  }) {
    if (provider != null && provider != AppDefaults.openRouterProvider) {
      return null;
    }
    if (model == null) {
      return provider != null || hasLegacyKey ? _legacyPreview : null;
    }
    return model == _legacyPreview || custom.contains(model) ? model : null;
  }

  /// Gets the stored OpenAI API key.
  Future<String> getApiKey() async {
    return _getSecureString(
      getMethod: MethodChannelMethods.getStoredApiKey,
      storeMethod: MethodChannelMethods.storeApiKey,
      legacyKey: _apiKeyKey,
    );
  }

  /// Saves the OpenAI API key.
  Future<void> setApiKey(String apiKey) async {
    await _setSecureString(
      storeMethod: MethodChannelMethods.storeApiKey,
      legacyKey: _apiKeyKey,
      value: apiKey.trim(),
    );
    await clearProviderAuthFailure(AppDefaults.openAiProvider);
  }

  /// Gets the selected API provider.
  Future<String> getProvider() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_providerKey) ?? AppDefaults.apiProvider;
  }

  /// Saves the API provider preference.
  Future<void> setProvider(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_providerKey, provider);
  }

  /// Gets the stored OpenRouter API key.
  Future<String> getOpenRouterApiKey() async {
    return _getSecureString(
      getMethod: MethodChannelMethods.getStoredOpenRouterApiKey,
      storeMethod: MethodChannelMethods.storeOpenRouterApiKey,
      legacyKey: _openRouterApiKeyKey,
    );
  }

  /// Saves the OpenRouter API key.
  Future<void> setOpenRouterApiKey(String apiKey) async {
    await _setSecureString(
      storeMethod: MethodChannelMethods.storeOpenRouterApiKey,
      legacyKey: _openRouterApiKeyKey,
      value: apiKey.trim(),
    );
    // If Keychain access delayed the upgrade, a key entered now must not
    // count as evidence that the user relied on the old default.
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getInt(_schemaVersionKey) ?? _currentSchemaVersion) < 4 &&
        !prefs.containsKey(_providerKey) &&
        !prefs.containsKey(_modelKey)) {
      await setProvider(ModelCatalogService.noSelection.provider);
    }
    await clearProviderAuthFailure(AppDefaults.openRouterProvider);
  }

  /// Gets the stored Anthropic API key.
  Future<String> getAnthropicApiKey() async {
    return _getSecureString(
      getMethod: MethodChannelMethods.getStoredAnthropicApiKey,
      storeMethod: MethodChannelMethods.storeAnthropicApiKey,
    );
  }

  /// Saves the Anthropic API key.
  Future<void> setAnthropicApiKey(String apiKey) async {
    await _setSecureString(
      storeMethod: MethodChannelMethods.storeAnthropicApiKey,
      value: apiKey.trim(),
    );
    await clearProviderAuthFailure(AppDefaults.anthropicProvider);
  }

  /// Gets a custom provider API key from secure storage.
  Future<String> getCustomProviderApiKey(String provider) async {
    try {
      final apiKey = await _channel.invokeMethod<String>(
        MethodChannelMethods.getStoredCustomProviderApiKey,
        {'provider': provider},
      );
      return apiKey?.trim() ?? '';
    } on MissingPluginException {
      return '';
    }
  }

  /// Saves a custom provider API key in secure storage. With a [baseUrl]
  /// native takes the new address at the same moment, and neither of them when
  /// the key cannot be saved.
  Future<void> setCustomProviderApiKey(
    String provider,
    String apiKey, {
    String? baseUrl,
  }) async {
    try {
      await _channel.invokeMethod<void>(
        MethodChannelMethods.storeCustomProviderApiKey,
        {
          'provider': provider,
          'apiKey': apiKey.trim(),
          'baseUrl': ?baseUrl,
        },
      );
    } on MissingPluginException {
      return;
    }
    await clearProviderAuthFailure(provider);
  }

  /// Deletes a custom provider API key from secure storage.
  Future<void> deleteCustomProviderApiKey(String provider) async {
    try {
      await _channel.invokeMethod<void>(
        MethodChannelMethods.deleteStoredCustomProviderApiKey,
        {'provider': provider},
      );
    } on MissingPluginException {
      return;
    }
    await clearProviderAuthFailure(provider);
  }

  /// Returns whether [provider] has a usable API key.
  ///
  /// Built-in providers keep their own keys; every other provider uses its
  /// custom provider key.
  Future<bool> hasApiKey(String provider) async {
    if (provider.isEmpty) return false;
    final key = switch (provider) {
      AppDefaults.openRouterProvider => await getOpenRouterApiKey(),
      AppDefaults.openAiProvider => await getApiKey(),
      AppDefaults.anthropicProvider => await getAnthropicApiKey(),
      _ => await getCustomProviderApiKey(provider),
    };
    return key.trim().isNotEmpty;
  }

  /// Returns the saved provider and model, or an empty selection if the
  /// model is hidden or no longer listed.
  Future<({String provider, String model})> activeSelection() async {
    final provider = await getProvider();
    final model = await getModel();
    if (provider.isEmpty || model.isEmpty) {
      return ModelCatalogService.noSelection;
    }
    final catalog = ModelCatalogService(
      selection: (provider: provider, model: model),
    );
    return ModelCatalogService.resolveSelection(
      provider: provider,
      model: model,
      models: await catalog.allModels(provider),
    );
  }

  /// Whether the selected model is visible and its provider has a key.
  Future<bool> hasReadyActiveProviderForRewrite() async {
    final selection = await activeSelection();
    return hasApiKey(selection.provider);
  }

  /// Records non-secret auth-failure metadata for a provider.
  Future<void> recordProviderAuthFailure({
    required String provider,
    required String message,
  }) async {
    if (!_isSupportedAuthFailureProvider(provider)) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final failure = ProviderAuthFailure(
      provider: provider,
      message: message.trim().isEmpty
          ? 'Invalid API key. Check settings.'
          : message.trim(),
      occurredAt: DateTime.now().toUtc(),
    );
    await prefs.setString(
      _providerAuthFailureKey(provider),
      jsonEncode(failure.toJson()),
    );
    _authFailureChanges.add(null);
  }

  /// Gets recorded auth-failure metadata for [provider], if any.
  Future<ProviderAuthFailure?> getProviderAuthFailure(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_providerAuthFailureKey(provider));
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return ProviderAuthFailure.fromJson(
        Map<String, Object?>.from(decoded),
      );
    } on FormatException {
      return null;
    }
  }

  /// Clears recorded auth-failure metadata for [provider].
  Future<void> clearProviderAuthFailure(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _providerAuthFailureKey(provider);
    if (!prefs.containsKey(key)) return;
    await prefs.remove(key);
    _authFailureChanges.add(null);
  }

  /// Gets the custom prompt template.
  Future<String> getCustomPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_customPromptKey) ?? '';
  }

  /// Saves the custom prompt template.
  Future<void> setCustomPrompt(String prompt) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customPromptKey, prompt);
  }

  /// Gets the stored user context.
  Future<String> getContext() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_contextKey) ?? '';
  }

  /// Part of the width that the text field takes beside the context field.
  ///
  /// A share and not a width, so what the user has set keeps its proportions
  /// when the window gets another size.
  Future<double> getSourceFieldShare() async {
    final prefs = await SharedPreferences.getInstance();
    final share = prefs.getDouble(_sourceFieldShareKey);
    if (share == null || !share.isFinite) return AppDefaults.sourceFieldShare;
    return share.clamp(
      AppDefaults.sourceFieldShareMin,
      AppDefaults.sourceFieldShareMax,
    );
  }

  /// Saves the share that the user has set by moving the border.
  Future<void> setSourceFieldShare(double share) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_sourceFieldShareKey, share);
  }

  /// Saves the user context.
  Future<void> setContext(String context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contextKey, context);
  }

  /// Returns the saved reasoning budget, defaulting for absent or stale values.
  Future<ReasoningEffort> getReasoningEffort() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_reasoningEffortKey);
    return ReasoningEffort.values
            .where((effort) => effort.name == value)
            .firstOrNull ??
        AppDefaults.reasoningEffort;
  }

  /// Saves the reasoning budget for all rewrite entry points.
  Future<void> setReasoningEffort(ReasoningEffort effort) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_reasoningEffortKey, effort.name);
  }

  /// Returns the saved processing tier, defaulting for absent or stale values.
  Future<RequestSpeed> getRequestSpeed() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_requestSpeedKey);
    return RequestSpeed.values.asNameMap()[value] ?? AppDefaults.requestSpeed;
  }

  /// Saves the requested processing tier for all rewrite entry points.
  Future<void> setRequestSpeed(RequestSpeed speed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_requestSpeedKey, speed.name);
  }

  /// Gets the selected LLM model.
  Future<String> getModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_modelKey) ?? AppDefaults.model;
  }

  /// Saves the LLM model preference.
  Future<void> setModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelKey, model);
  }

  /// Gets the correction shortcut.
  Future<String> getShortcut() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_shortcutKey) ?? AppDefaults.correctionShortcut;
  }

  /// Saves the correction shortcut.
  Future<void> setShortcut(String shortcut) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_shortcutKey, shortcut);
  }

  /// Gets the replace context shortcut.
  Future<String> getReplaceShortcut() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_shortcutReplaceKey) ?? AppDefaults.replaceShortcut;
  }

  /// Saves the replace context shortcut.
  Future<void> setReplaceShortcut(String shortcut) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_shortcutReplaceKey, shortcut);
  }

  /// Gets the append context shortcut.
  Future<String> getAppendShortcut() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_shortcutAppendKey) ?? AppDefaults.appendShortcut;
  }

  /// Saves the append context shortcut.
  Future<void> setAppendShortcut(String shortcut) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_shortcutAppendKey, shortcut);
  }

  /// Restores all global shortcuts to [AppDefaults].
  Future<void> resetShortcutsToDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_shortcutKey, AppDefaults.correctionShortcut);
    await prefs.setString(_shortcutReplaceKey, AppDefaults.replaceShortcut);
    await prefs.setString(_shortcutAppendKey, AppDefaults.appendShortcut);
  }

  /// Gets the default variant preference. A saved value that nobody knows
  /// counts as none.
  Future<CorrectionVariantKind> getDefaultVariant() async {
    final prefs = await SharedPreferences.getInstance();
    return CorrectionVariantKind.tryParseLabel(
          prefs.getString(_defaultVariantKey) ?? '',
        ) ??
        AppDefaults.variant;
  }

  /// Saves the default variant preference.
  Future<void> setDefaultVariant(CorrectionVariantKind variant) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultVariantKey, variant.wireValue);
  }

  /// Gets the screenshot context mode.
  Future<ScreenshotContextMode> getScreenshotContextMode() async {
    final prefs = await SharedPreferences.getInstance();
    return ScreenshotContextMode.fromValue(
      prefs.getString(_screenshotContextModeKey),
    );
  }

  /// Saves the screenshot context mode.
  Future<void> setScreenshotContextMode(ScreenshotContextMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_screenshotContextModeKey, mode.value);
  }

  /// Gets the App context (Accessibility) mode.
  Future<AccessibilityContextMode> getAccessibilityContextMode() async {
    final prefs = await SharedPreferences.getInstance();
    return AccessibilityContextMode.fromValue(
      prefs.getString(_accessibilityContextModeKey),
    );
  }

  /// Saves the App context (Accessibility) mode.
  Future<void> setAccessibilityContextMode(
    AccessibilityContextMode mode,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessibilityContextModeKey, mode.value);
  }

  /// Gets the pending screenshot context mode, if non-off intent is saved.
  Future<ScreenshotContextMode?> getPendingScreenshotContextMode() async {
    final prefs = await SharedPreferences.getInstance();
    final mode = ScreenshotContextMode.fromValue(
      prefs.getString(_pendingScreenshotContextModeKey),
    );
    return mode == ScreenshotContextMode.off ? null : mode;
  }

  /// Saves a non-off screenshot context mode as pending user intent.
  Future<void> setPendingScreenshotContextMode(
    ScreenshotContextMode mode,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (mode == ScreenshotContextMode.off) {
      await prefs.remove(_pendingScreenshotContextModeKey);
      return;
    }
    await prefs.setString(_pendingScreenshotContextModeKey, mode.value);
  }

  /// Clears pending screenshot context intent.
  Future<void> clearPendingScreenshotContextMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingScreenshotContextModeKey);
  }

  /// Gets local appearance preferences.
  Future<AppearancePreferences> getAppearancePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final rawValue = prefs.getString(_appearancePreferencesKey);
    if (rawValue == null || rawValue.isEmpty) {
      return const AppearancePreferences.defaults();
    }

    try {
      final decoded = jsonDecode(rawValue);
      if (decoded is! Map<String, Object?>) {
        return const AppearancePreferences.defaults();
      }
      return AppearancePreferences.fromJson(decoded);
    } on FormatException {
      return const AppearancePreferences.defaults();
    }
  }

  /// Saves local appearance preferences as one versioned object.
  Future<void> setAppearancePreferences(
    AppearancePreferences preferences,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _appearancePreferencesKey,
      jsonEncode(preferences.toJson()),
    );
  }

  /// Reads a Keychain value; a non-null [legacyKey] migrates a value saved
  /// in SharedPreferences by older versions. Keys that never lived there
  /// pass `null` and never touch SharedPreferences.
  Future<String> _getSecureString({
    required String getMethod,
    required String storeMethod,
    String? legacyKey,
  }) async {
    try {
      final stored = await _channel.invokeMethod<String>(getMethod);
      if (stored != null && stored.isNotEmpty) {
        return stored.trim();
      }
      if (legacyKey == null) {
        return '';
      }

      final legacyValue = (await _readLegacyString(legacyKey)).trim();
      if (legacyValue.isEmpty) {
        return '';
      }

      await _channel.invokeMethod<void>(storeMethod, legacyValue);
      await _removeLegacyString(legacyKey);
      return legacyValue;
    } on MissingPluginException {
      if (legacyKey == null) {
        return '';
      }
      return _readLegacyString(legacyKey);
    }
  }

  Future<void> _setSecureString({
    required String storeMethod,
    required String value,
    String? legacyKey,
  }) async {
    final normalized = value.trim();
    try {
      await _channel.invokeMethod<void>(storeMethod, normalized);
      if (legacyKey != null) {
        await _removeLegacyString(legacyKey);
      }
    } on MissingPluginException {
      if (legacyKey == null) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(legacyKey, normalized);
    }
  }

  Future<String> _readLegacyString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key) ?? '';
  }

  Future<void> _removeLegacyString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  bool _isSupportedAuthFailureProvider(String provider) {
    return provider.trim().isNotEmpty;
  }

  String _providerAuthFailureKey(String provider) {
    return '$_providerAuthFailurePrefix$provider';
  }
}
