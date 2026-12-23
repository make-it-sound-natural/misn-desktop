import 'dart:async';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/constants/shortcut_status.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';
import 'package:make_it_sound_natural/models/style_taken.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/speed_tracking_service.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// A saved screenshot context mode and its Screen Recording status.
typedef SavedScreenshotContext = ({
  ScreenshotContextMode mode,
  ScreenRecordingPermissionStatus status,
});

/// Service for managing global keyboard shortcuts and Flutter-Swift
/// communication.
class ShortcutService {
  /// Returns the singleton instance of ShortcutService.
  factory ShortcutService() => _instance;

  ShortcutService._internal() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }
  final Logger _log = getLogger('ShortcutService');
  static const MethodChannel _channel = MethodChannel(
    MethodChannelMethods.channelName,
  );

  final _statusController = StreamController<ShortcutStatus>.broadcast();

  /// Stream of shortcut status changes.
  Stream<ShortcutStatus> get statusStream => _statusController.stream;

  final _textCapturedController = StreamController<String>.broadcast();

  /// Stream of captured text from the active application.
  ///
  /// Each text begins a run of the shortcut. The run ends with the next event
  /// of [variantsGeneratedStream] or [rewriteCancelledStream], or it makes
  /// room for a newer one.
  Stream<String> get textCapturedStream => _textCapturedController.stream;

  final _variantsGeneratedController = StreamController<String>.broadcast();

  /// Stream of generated variant content from the LLM.
  Stream<String> get variantsGeneratedStream =>
      _variantsGeneratedController.stream;

  String? _lastVariants;

  /// The last generated variants content, cached for UI restoration.
  String? get lastVariants => _lastVariants;

  String? _lastCapturedText;

  /// The provider that the last run of the shortcut has asked. The user may
  /// choose another one before it answers.
  Future<String>? _askedProvider;

  /// The last captured text, cached for UI restoration.
  String? get lastCapturedText => _lastCapturedText;

  final _rewriteCancelledController = StreamController<void>.broadcast();

  /// Emits when a run of the shortcut is over and has brought no text.
  ///
  /// Either somebody has stopped it, or it has failed. The bubble shows a
  /// failure first; the reason follows on [failureStream] a moment later.
  Stream<void> get rewriteCancelledStream => _rewriteCancelledController.stream;

  final _failureController = StreamController<RewriteFailure>.broadcast();

  /// Stream of the reasons why a shortcut has failed.
  ///
  /// The window is on its way to the front when one comes. For
  /// [RewriteFailureReason.setup] it should open the settings, the others are
  /// for a message.
  Stream<RewriteFailure> get failureStream => _failureController.stream;

  final _styleTakenController = StreamController<StyleTaken>.broadcast();

  /// Stream of styles that the user takes outside of the window.
  Stream<StyleTaken> get styleTakenStream => _styleTakenController.stream;

  final _screenshotSkippedController =
      StreamController<ScreenshotSkipReason>.broadcast();

  /// Emits when the shortcut has pasted a text for which the model got no
  /// screenshot, although the user wants to send one.
  Stream<ScreenshotSkipReason> get screenshotSkippedStream =>
      _screenshotSkippedController.stream;

  final _reduceMotionController = StreamController<bool>.broadcast();

  /// Emits when "Reduce motion" was turned on or off in macOS.
  Stream<bool> get reduceMotionStream => _reduceMotionController.stream;

  final _errorController = StreamController<String>.broadcast();

  /// Stream of error messages from shortcut operations.
  Stream<String> get errorStream => _errorController.stream;

  final _notEditableController = StreamController<String>.broadcast();

  /// Stream of messages when text cannot be edited.
  Stream<String> get notEditableStream => _notEditableController.stream;

  final _openSettingsController = StreamController<void>.broadcast();

  /// Stream that emits when settings should be opened.
  Stream<void> get openSettingsStream => _openSettingsController.stream;

  // Singleton instance
  static final ShortcutService _instance = ShortcutService._internal();

  /// Initializes the shortcut service and registers global shortcuts.
  Future<void> initialize() async {
    try {
      await _channel.invokeMethod(MethodChannelMethods.registerShortcut);
    } on PlatformException catch (e) {
      _log.warning('Failed to register shortcut: ${e.message}');
      _errorController.add('Failed to register shortcut: ${e.message}');
    } on MissingPluginException catch (e) {
      _log.warning('Shortcut channel not available: $e');
    }
  }

  /// Loads settings from storage and syncs them to the native layer.
  Future<void> loadAndSyncSettings() async {
    final settings = SettingsService();

    final (:provider, :model) = await settings.activeSelection();
    await setProvider(provider);

    // Load and sync API key
    final apiKey = await _keyOrNone(settings.getApiKey());
    if (apiKey.isNotEmpty) {
      await setApiKey(apiKey);
    }

    // Load and sync OpenRouter API key
    final openRouterApiKey = await _keyOrNone(settings.getOpenRouterApiKey());
    if (openRouterApiKey.isNotEmpty) {
      await setOpenRouterApiKey(openRouterApiKey);
    }

    // Load and sync Anthropic API key
    final anthropicApiKey = await _keyOrNone(settings.getAnthropicApiKey());
    if (anthropicApiKey.isNotEmpty) {
      await setAnthropicApiKey(anthropicApiKey);
    }

    // Load and sync context
    final context = await settings.getContext();
    if (context.isNotEmpty) {
      await setContext(context);
    }

    await setModel(provider: provider, model: model);

    final providerCatalog = ProviderCatalogService();
    final providerEntry = await providerCatalog.providerById(provider);
    if (providerEntry != null && !providerEntry.isBuiltIn) {
      final customKey = await _keyOrNone(
        settings.getCustomProviderApiKey(provider),
      );
      await setCustomProviderConfig(
        provider: provider,
        baseUrl: providerEntry.baseUrl,
        apiKey: customKey,
      );
    }

    await syncShortcuts();

    // Load and sync default variant
    final defaultVariant = await settings.getDefaultVariant();
    await setDefaultVariant(defaultVariant);

    // Load, restore, and sync screenshot context mode.
    await restoreScreenshotContextMode(settings);

    // Native keeps App context off until this sync.
    await setAccessibilityContextMode(
      await settings.getAccessibilityContextMode(),
    );

    // Load and sync custom prompt
    final customPrompt = await settings.getCustomPrompt();
    if (customPrompt.isNotEmpty) {
      await setCustomPrompt(customPrompt);
    }

    final targetProfileService = TargetProfileService();
    final selectionRequired = await targetProfileService.isSelectionRequired();
    final selectedProfile = await targetProfileService.getSelectedProfile();
    final fallbackProfile = selectionRequired || selectedProfile != null
        ? null
        : await targetProfileService.getProfileById(
            TargetProfileService.defaultProfileId,
          );
    await setTargetProfile(
      selectedProfile ?? fallbackProfile,
      selectionRequired: selectionRequired,
    );
  }

  /// The [key] of a provider, or an empty one when the Keychain does not give
  /// it. A locked Keychain should not keep the other settings from native.
  Future<String> _keyOrNone(Future<String> key) async {
    try {
      return await key;
    } on PlatformException catch (e) {
      _log.warning('Could not read the key of a provider', e);
      return '';
    }
  }

  /// Registers the saved shortcuts. An empty one keeps the keys that it has.
  Future<void> syncShortcuts() async {
    final settings = SettingsService();
    final correction = await settings.getShortcut();
    final replace = await settings.getReplaceShortcut();
    final append = await settings.getAppendShortcut();
    // macOS does not give keys to a shortcut while another one of the app
    // still has them. So all of them let go first.
    await disableShortcuts();
    try {
      if (correction.isNotEmpty) await updateShortcut(correction);
      if (replace.isNotEmpty) await updateReplaceShortcut(replace);
      if (append.isNotEmpty) await updateAppendShortcut(append);
    } finally {
      // A shortcut that has got no new keys gets its old ones back.
      await enableShortcuts();
    }
  }

  /// Checks the saved screenshot context mode without prompting, saves the
  /// result and syncs native. A pending mode wins over the active one: it is
  /// the newer choice. Returns null when no mode is saved.
  Future<SavedScreenshotContext?> restoreScreenshotContextMode(
    SettingsService settings,
  ) async {
    final mode =
        await settings.getPendingScreenshotContextMode() ??
        await settings.getScreenshotContextMode();
    if (mode == ScreenshotContextMode.off) {
      await setScreenshotContextMode(ScreenshotContextMode.off);
      return null;
    }
    final status = await checkScreenRecordingPermission(mode);
    await saveScreenshotContextMode(settings, mode, status);
    return (mode: mode, status: status);
  }

  /// Saves [mode] for a Screen Recording [status] and syncs native: granted
  /// turns it on, a missing permission keeps it pending, unsupported drops
  /// it. Pass [ScreenRecordingPermissionStatus.granted] to save Off.
  Future<void> saveScreenshotContextMode(
    SettingsService settings,
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) async {
    final activeMode = status == ScreenRecordingPermissionStatus.granted
        ? mode
        : ScreenshotContextMode.off;
    await settings.setScreenshotContextMode(activeMode);
    if (status.isPending) {
      await settings.setPendingScreenshotContextMode(mode);
    } else {
      await settings.clearPendingScreenshotContextMode();
    }
    await setScreenshotContextMode(activeMode);
  }

  /// Checks if accessibility permissions are granted.
  Future<bool> checkAccessibilityPermissions() async {
    try {
      final isTrusted = await _channel.invokeMethod<bool>(
        MethodChannelMethods.checkAccessibilityPermissions,
      );
      return isTrusted ?? false;
    } on PlatformException catch (e) {
      _log.warning('Failed to check permissions: ${e.message}');
      return false;
    } on MissingPluginException catch (e) {
      _log.warning('Accessibility permission channel unavailable: $e');
      return false;
    }
  }

  /// Requests Accessibility permission through the native prompt or settings.
  Future<bool> requestAccessibilityPermission() async {
    try {
      final isTrusted = await _channel.invokeMethod<bool>(
        MethodChannelMethods.requestAccessibilityPermission,
      );
      return isTrusted ?? false;
    } on PlatformException catch (e) {
      _log.warning('Failed to request Accessibility permission: ${e.message}');
      return false;
    } on MissingPluginException catch (e) {
      _log.warning('Accessibility permission channel unavailable: $e');
      return false;
    }
  }

  /// Replaces this app's own previous paste in the app the text came from.
  ///
  /// Returns false when the native side declined — no tracked app, nothing
  /// pasted by us, or the field has changed since — in which case the text is
  /// only on the clipboard.
  Future<bool> replaceTextInOriginalApp(String text) async {
    try {
      final replaced = await _channel.invokeMethod<bool>(
        MethodChannelMethods.replaceTextInOriginalApp,
        text,
      );
      return replaced ?? false;
    } on PlatformException catch (e) {
      _log.warning('Failed to replace text: ${e.message}');
      return false;
    }
  }

  /// Generates variants using the native background service.
  ///
  /// Returns the raw content string (which contains the marked variants).
  ///
  /// Throws a [PlatformException]. Its details are the [RewriteFailure], or
  /// its code is [MethodChannelMethods.cancelledCode] when the rewrite was
  /// stopped or a newer one has taken its place.
  Future<String> generateVariants(String text) async {
    // Nobody waits for it when the rewrite fails.
    final provider = SettingsService().getProvider()..ignore();
    try {
      final result = await _channel.invokeMethod<String>(
        MethodChannelMethods.generateVariants,
        text,
      );
      if (result == null) {
        // No body and no error is still a failed run. Treating it as success
        // would clear the auth-failure record the native side just wrote and
        // hand the caller an empty string to parse into blank variants.
        throw PlatformException(
          code: 'EMPTY_RESPONSE',
          message: 'Request failed. Try again.',
        );
      }
      // Only a real response proves that the stored credentials still work,
      // and only those of the provider that was asked.
      await SettingsService().clearProviderAuthFailure(await provider);
      return result;
    } on PlatformException catch (e) {
      if (e.code == MethodChannelMethods.cancelledCode) rethrow;
      _log.warning('Failed to generate variants: ${e.code}');
      final failure = await _readFailure(
        e.details,
        message: e.message ?? 'Request failed. Try again.',
      );
      _errorController.add(failure.message);
      throw PlatformException(
        code: e.code,
        message: failure.message,
        details: failure,
      );
    }
  }

  /// Stops the rewrite that goes on, whoever has started it.
  ///
  /// [generateVariants] then throws, and [rewriteCancelledStream] emits for a
  /// run of the shortcut.
  Future<void> cancelRewrite() =>
      _tryInvoke<void>(MethodChannelMethods.cancelRewrite);

  /// Reads what native says about a failure.
  ///
  /// A rejected key is saved first, so that whoever hears of the failure finds
  /// the provider marked already.
  Future<RewriteFailure> _readFailure(
    Object? arguments, {
    String message = '',
  }) async {
    final values = arguments is Map ? arguments : const <Object?, Object?>{};
    final provider = values['provider'] as String?;
    final entry = provider == null
        ? null
        : await ProviderCatalogService().providerById(provider);
    final failure = RewriteFailure(
      reason: RewriteFailureReason.fromName(values['reason']),
      message: values['message'] as String? ?? message,
      providerName: entry?.displayName ?? provider,
    );
    if (failure.reason == RewriteFailureReason.auth && provider != null) {
      await SettingsService().recordProviderAuthFailure(
        provider: provider,
        message: failure.message,
      );
    }
    return failure;
  }

  /// The answer to a shortcut proves that the stored credentials still work.
  Future<void> _clearFailureOfAskedProvider() async {
    final provider = _askedProvider ?? SettingsService().getProvider();
    await SettingsService().clearProviderAuthFailure(await provider);
  }

  /// Calls native. When that fails, the result is null and the log says why.
  Future<T?> _tryInvoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      _log.warning('$method failed: ${e.code}', e);
    } on MissingPluginException catch (e) {
      _log.warning('$method is not available', e);
    }
    return null;
  }

  /// Sets the OpenAI API key in the native layer.
  Future<void> setApiKey(String apiKey) async {
    try {
      await _channel.invokeMethod(MethodChannelMethods.setApiKey, apiKey);
    } on PlatformException catch (e) {
      _log.warning('Failed to set API key: ${e.message}');
    }
  }

  /// Sets the API provider in the native layer.
  Future<void> setProvider(String provider) async {
    try {
      _log.info('Sending setProvider to native: $provider');
      await _channel.invokeMethod(MethodChannelMethods.setProvider, provider);
    } on PlatformException catch (e) {
      _log.warning('Failed to set provider: ${e.message}');
    }
  }

  /// Sets the OpenRouter API key in the native layer.
  Future<void> setOpenRouterApiKey(String apiKey) async {
    try {
      await _channel.invokeMethod(
        MethodChannelMethods.setOpenRouterApiKey,
        apiKey,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to set OpenRouter API key: ${e.message}');
    }
  }

  /// Sets the Anthropic API key in the native layer.
  Future<void> setAnthropicApiKey(String apiKey) async {
    try {
      await _channel.invokeMethod(
        MethodChannelMethods.setAnthropicApiKey,
        apiKey,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to set Anthropic API key: ${e.message}');
    }
  }

  /// Tells native the address of a provider that the user has added. Without an
  /// [apiKey] native keeps the one that it has read.
  Future<void> setCustomProviderConfig({
    required String provider,
    required String baseUrl,
    String? apiKey,
  }) async {
    try {
      await _channel.invokeMethod(
        MethodChannelMethods.setCustomProviderConfig,
        {'provider': provider, 'baseUrl': baseUrl, 'apiKey': ?apiKey},
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to set custom provider config: ${e.message}');
    } on MissingPluginException catch (e) {
      _log.warning('Custom provider channel unavailable: $e');
    }
  }

  /// Sets the user context in the native layer.
  Future<void> setContext(String context) async {
    try {
      await _channel.invokeMethod(MethodChannelMethods.setContext, context);
    } on PlatformException catch (e) {
      _log.warning('Failed to set context: ${e.message}');
    }
  }

  /// Applies the reasoning budget supported by [provider].
  Future<void> setReasoningEffort(
    ReasoningEffort requested, {
    required String provider,
  }) async {
    final effort = ModelCatalog.effectiveReasoning(
      provider: provider,
      requested: requested,
    );
    await _channel.invokeMethod<void>(
      MethodChannelMethods.setReasoningEffort,
      effort.name,
    );
  }

  /// Applies the processing tier supported by [provider].
  Future<void> setRequestSpeed(
    RequestSpeed requested, {
    required String provider,
  }) async {
    final speed = ModelCatalog.effectiveSpeed(
      provider: provider,
      requested: requested,
    );
    await _channel.invokeMethod<void>(
      MethodChannelMethods.setRequestSpeed,
      speed.name,
    );
  }

  Future<void> _syncRequestSettings(String provider) async {
    final settings = SettingsService();
    try {
      await setReasoningEffort(
        await settings.getReasoningEffort(),
        provider: provider,
      );
      await setRequestSpeed(
        await settings.getRequestSpeed(),
        provider: provider,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to sync request settings: ${e.message}');
    } on MissingPluginException catch (e) {
      _log.warning('Request settings channel unavailable: $e');
    }
  }

  /// Sets the LLM model in the native layer, with the reasoning and speed
  /// the [provider] supports.
  Future<void> setModel({
    required String provider,
    required String model,
  }) async {
    try {
      _log.info('Sending setModel to native: $model');
      await _channel.invokeMethod(MethodChannelMethods.setModel, model);
      await _syncRequestSettings(provider);
    } on PlatformException catch (e) {
      _log.warning('Failed to set model: ${e.message}');
    }
  }

  /// Sets the default variant in the native layer.
  Future<void> setDefaultVariant(String variant) async {
    try {
      _log.info('Sending setDefaultVariant to native: $variant');
      await _channel.invokeMethod(
        MethodChannelMethods.setDefaultVariant,
        variant,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to set default variant: ${e.message}');
    }
  }

  /// Sets screenshot context mode in the native layer.
  Future<void> setScreenshotContextMode(ScreenshotContextMode mode) async {
    try {
      _log.info('Sending setScreenshotContextMode to native: ${mode.value}');
      await _channel.invokeMethod(
        MethodChannelMethods.setScreenshotContextMode,
        mode.value,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to set screenshot context mode: ${e.message}');
    }
  }

  /// Sets App context (Accessibility) mode in the native layer.
  Future<void> setAccessibilityContextMode(
    AccessibilityContextMode mode,
  ) async {
    try {
      _log.info('Sending setAccessibilityContextMode to native: ${mode.value}');
      await _channel.invokeMethod(
        MethodChannelMethods.setAccessibilityContextMode,
        mode.value,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to set accessibility context mode: ${e.message}');
    }
  }

  /// Checks Screen Recording permission without showing a prompt.
  Future<ScreenRecordingPermissionStatus> checkScreenRecordingPermission(
    ScreenshotContextMode mode,
  ) async {
    if (mode == ScreenshotContextMode.off) {
      return ScreenRecordingPermissionStatus.granted;
    }

    try {
      final response = await _channel.invokeMapMethod<String, String>(
        MethodChannelMethods.checkScreenRecordingPermission,
        mode.value,
      );
      return ScreenRecordingPermissionStatus.fromValue(response?['status']);
    } on PlatformException catch (e) {
      _log.warning('Failed to check Screen Recording permission: ${e.message}');
      return ScreenRecordingPermissionStatus.manualGrantRequired;
    } on MissingPluginException catch (e) {
      _log.warning('Screen Recording permission check unavailable: $e');
      return ScreenRecordingPermissionStatus.manualGrantRequired;
    }
  }

  /// Requests Screen Recording permission for screenshot context.
  Future<ScreenRecordingPermissionStatus> requestScreenRecordingPermission(
    ScreenshotContextMode mode,
  ) async {
    if (mode == ScreenshotContextMode.off) {
      return ScreenRecordingPermissionStatus.granted;
    }

    try {
      _log.info('Requesting Screen Recording permission: ${mode.value}');
      final response = await _channel.invokeMapMethod<String, String>(
        MethodChannelMethods.requestScreenRecordingPermission,
        mode.value,
      );
      return ScreenRecordingPermissionStatus.fromValue(response?['status']);
    } on PlatformException catch (e) {
      _log.warning(
        'Failed to request Screen Recording permission: ${e.message}',
      );
      return ScreenRecordingPermissionStatus.manualGrantRequired;
    } on MissingPluginException catch (e) {
      _log.warning('Screen Recording permission channel unavailable: $e');
      return ScreenRecordingPermissionStatus.manualGrantRequired;
    }
  }

  /// Shows the native Screen Recording permission helper.
  Future<bool> presentScreenRecordingPermissionGuide({
    required String title,
    required String message,
    required String dragInstruction,
    required String openSettings,
    required String revealInFinder,
    required String checkAgain,
    required String cancel,
    required String stillMissing,
    required String debugHint,
    bool manualAddRequired = true,
    bool openSettingsOnAppear = false,
  }) async {
    try {
      final isGranted = await _channel.invokeMethod<bool>(
        MethodChannelMethods.presentScreenRecordingPermissionGuide,
        {
          'title': title,
          'message': message,
          'dragInstruction': dragInstruction,
          'openSettings': openSettings,
          'revealInFinder': revealInFinder,
          'checkAgain': checkAgain,
          'cancel': cancel,
          'stillMissing': stillMissing,
          'debugHint': debugHint,
          'manualAddRequired': manualAddRequired,
          'openSettingsOnAppear': openSettingsOnAppear,
        },
      );
      return isGranted ?? false;
    } on PlatformException catch (e) {
      _log.warning(
        'Failed to present Screen Recording permission guide: ${e.message}',
      );
      return false;
    } on MissingPluginException catch (e) {
      _log.warning('Screen Recording permission guide unavailable: $e');
      return false;
    }
  }

  /// Sets the custom prompt template in the native layer.
  Future<void> setCustomPrompt(String prompt) async {
    try {
      _log.info('Sending setCustomPrompt to native (length: ${prompt.length})');
      await _channel.invokeMethod(MethodChannelMethods.setCustomPrompt, prompt);
    } on PlatformException catch (e) {
      _log.warning('Failed to set custom prompt: ${e.message}');
    }
  }

  /// Sets the active target profile in the native layer.
  Future<void> setTargetProfile(
    TargetProfile? profile, {
    required bool selectionRequired,
  }) async {
    try {
      _log.info(
        'Sending setTargetProfile to native: ${profile?.id ?? 'none'}, '
        'selectionRequired=$selectionRequired',
      );
      await _channel.invokeMethod(MethodChannelMethods.setTargetProfile, {
        'id': profile?.id,
        'instruction': profile?.instruction,
        'selectionRequired': selectionRequired,
      });
    } on PlatformException catch (e) {
      _log.warning('Failed to set target profile: ${e.message}');
    }
  }

  /// Gets the default prompt template from the native layer.
  Future<String> getDefaultPrompt() async {
    try {
      final result = await _channel.invokeMethod<String>(
        MethodChannelMethods.getDefaultPrompt,
      );
      return result ?? '';
    } on PlatformException catch (e) {
      _log.warning('Failed to get default prompt: ${e.message}');
      return '';
    }
  }

  /// Reads the persisted diagnostics switch from native.
  Future<bool> getDiagnosticsEnabled() async {
    try {
      final enabled = await _channel.invokeMethod<bool>(
        MethodChannelMethods.getDiagnosticsEnabled,
      );
      return enabled ?? false;
    } on PlatformException catch (e) {
      _log.warning('Failed to read diagnostics setting: ${e.code}');
      return false;
    }
  }

  /// Updates the native switch, returning false if the folder cannot be made.
  Future<bool> setDiagnosticsEnabled({required bool enabled}) async {
    try {
      await _channel.invokeMethod<void>(
        MethodChannelMethods.setDiagnosticsEnabled,
        enabled,
      );
      return true;
    } on PlatformException catch (e) {
      _log.warning('Failed to set diagnostics setting: ${e.code}');
      return false;
    }
  }

  /// Asks native to create and open the diagnostics folder in Finder,
  /// returning false if the folder cannot be made.
  Future<bool> showDiagnosticsFolder() async {
    try {
      await _channel.invokeMethod<void>(
        MethodChannelMethods.showDiagnosticsFolder,
      );
      return true;
    } on PlatformException catch (e) {
      _log.warning('Failed to show diagnostics folder: ${e.code}');
      return false;
    }
  }

  /// Whether there are logs or request records to delete.
  ///
  /// Without an answer there may be some, so nobody is kept from deleting
  /// them.
  Future<bool> hasDiagnostics() async =>
      await _tryInvoke<bool>(MethodChannelMethods.hasDiagnostics) ?? true;

  /// Deletes local request records, returning false if native reports an error.
  Future<bool> deleteDiagnostics() async {
    try {
      await _channel.invokeMethod<void>(MethodChannelMethods.deleteDiagnostics);
      return true;
    } on PlatformException catch (e) {
      _log.warning('Failed to delete diagnostics: ${e.code}');
      return false;
    }
  }

  /// Temporarily disables global shortcuts (e.g., during shortcut recording).
  Future<void> disableShortcuts() async {
    try {
      _log.info('Sending disableShortcuts to native');
      await _channel.invokeMethod(MethodChannelMethods.disableShortcuts);
    } on PlatformException catch (e) {
      _log.warning('Failed to disable shortcuts: ${e.message}');
    }
  }

  /// Re-enables global shortcuts.
  Future<void> enableShortcuts() async {
    try {
      _log.info('Sending enableShortcuts to native');
      await _channel.invokeMethod(MethodChannelMethods.enableShortcuts);
    } on PlatformException catch (e) {
      _log.warning('Failed to enable shortcuts: ${e.message}');
    }
  }

  /// Updates the correction shortcut.
  Future<void> updateShortcut(String shortcut) async {
    try {
      _log.info('Sending updateShortcut to native: $shortcut');
      await _channel.invokeMethod(
        MethodChannelMethods.updateShortcut,
        shortcut,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to update shortcut: ${e.message}');
      _errorController.add('Failed to update shortcut: ${e.message}');
    }
  }

  /// Updates the replace context shortcut.
  Future<void> updateReplaceShortcut(String shortcut) async {
    try {
      _log.info('Sending updateReplaceShortcut to native: $shortcut');
      await _channel.invokeMethod(
        MethodChannelMethods.updateReplaceShortcut,
        shortcut,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to update replace shortcut: ${e.message}');
    }
  }

  /// Updates the append context shortcut.
  Future<void> updateAppendShortcut(String shortcut) async {
    try {
      _log.info('Sending updateAppendShortcut to native: $shortcut');
      await _channel.invokeMethod(
        MethodChannelMethods.updateAppendShortcut,
        shortcut,
      );
    } on PlatformException catch (e) {
      _log.warning('Failed to update append shortcut: ${e.message}');
    }
  }

  /// Asks native whether [shortcut] can be used.
  ///
  /// `takenBy` is the English name of what uses it already. It is null when the
  /// shortcut cannot be used for another reason.
  Future<({bool isValid, String? takenBy})> validateShortcut(
    String shortcut,
  ) async {
    final answer = await _tryInvoke<Object>(
      MethodChannelMethods.validateShortcut,
      shortcut,
    );
    return switch (answer) {
      {'isValid': true} => (isValid: true, takenBy: null),
      // Not a name: native does not know one of the keys.
      {'conflictName': 'Invalid format'} => (isValid: false, takenBy: null),
      {'conflictName': final String name} => (isValid: false, takenBy: name),
      _ => (isValid: false, takenBy: null),
    };
  }

  /// The names that the keys have in a saved shortcut on the keyboard that the
  /// user types with now. A key without a name cannot be used.
  Future<Map<PhysicalKeyboardKey, String>> getKeyNames() async {
    final names = await _tryInvoke<Map<Object?, Object?>>(
      MethodChannelMethods.getKeyNames,
    );
    return {
      for (final MapEntry(:key, :value) in (names ?? const {}).entries)
        if (value is String) ?kMacOsToPhysicalKey[key]: value,
    };
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case MethodChannelMethods.storeContext:
        if (call.arguments is Map) {
          final args = call.arguments as Map;
          final text = args['text'] as String;
          final replace = args['replace'] as bool;
          await _handleStoreContext(text, replace);
        }
      case MethodChannelMethods.onStatusChanged:
        if (call.arguments is String) {
          final status = ShortcutStatus.fromString(call.arguments as String);
          if (status != null) {
            _statusController.add(status);
          }
        }
      case MethodChannelMethods.onTextCaptured:
        if (call.arguments is String) {
          _askedProvider = SettingsService().getProvider()..ignore();
          _lastCapturedText = call.arguments as String;
          _textCapturedController.add(_lastCapturedText!);
        }
      case MethodChannelMethods.onVariantsGenerated:
        if (call.arguments is String) {
          _lastVariants = call.arguments as String;
          _variantsGeneratedController.add(_lastVariants!);
          await _clearFailureOfAskedProvider();
        }
      case MethodChannelMethods.onRewriteStopped:
        _rewriteCancelledController.add(null);
      case MethodChannelMethods.onRewriteFailed:
        final failure = await _readFailure(call.arguments);
        unawaited(bringToForeground());
        _failureController.add(failure);
      case MethodChannelMethods.onStyleTaken:
        if (call.arguments is Map) _handleStyleTaken(call.arguments as Map);
      case MethodChannelMethods.onScreenshotSkipped:
        _screenshotSkippedController.add(
          ScreenshotSkipReason.fromName(call.arguments),
        );
      case MethodChannelMethods.onSuccess:
        await _clearFailureOfAskedProvider();
        _statusController.add(ShortcutStatus.success);
      case MethodChannelMethods.onError:
        if (call.arguments is String) {
          _errorController.add(call.arguments as String);
          _statusController.add(ShortcutStatus.error);
        }
      case MethodChannelMethods.onProviderAuthFailure:
        if (call.arguments is Map) {
          final args = call.arguments as Map;
          final provider = args['provider'] as String?;
          final message = args['message'] as String?;
          if (provider != null && message != null) {
            await SettingsService().recordProviderAuthFailure(
              provider: provider,
              message: message,
            );
            _errorController.add(message);
            _statusController.add(ShortcutStatus.error);
          }
        }
      case MethodChannelMethods.onNotEditable:
        if (call.arguments is String) {
          _notEditableController.add(call.arguments as String);
          _statusController.add(ShortcutStatus.notEditable);
        }
      case MethodChannelMethods.openSettings:
        _log.info('Received openSettings from native!');
        _openSettingsController.add(null);
      case MethodChannelMethods.onTimingData:
        if (call.arguments is Map) {
          final args = call.arguments as Map;
          final model = args['model'] as String?;
          final seconds = args['seconds'] as double?;
          _log.info('Received timing data - model: $model, seconds: $seconds');
          if (model != null && seconds != null) {
            await SpeedTrackingService().recordTime(model, seconds);
            _log.info('Recorded timing for $model');
          }
        }
      case MethodChannelMethods.onReduceMotionChanged:
        if (call.arguments is bool) {
          _reduceMotionController.add(call.arguments as bool);
        }
      default:
        _log.warning('Unknown method ${call.method}');
    }
  }

  void _handleStyleTaken(Map<Object?, Object?> arguments) {
    final variant = arguments['variant'] as String? ?? '';
    final kind = CorrectionVariantKind.tryParseLabel(variant);
    if (kind == null) return;
    _styleTakenController.add(
      StyleTaken(kind: kind, isReplaced: arguments['replaced'] == true),
    );
  }

  Future<void> _handleStoreContext(String text, bool replace) async {
    final settings = SettingsService();
    if (replace) {
      await settings.setContext(text);
      await setContext(text);
      _statusController.add(ShortcutStatus.contextReplaced);
    } else {
      final old = await settings.getContext();
      final newContext = old.isEmpty ? text : '$old\n\n---\n\n$text';
      await settings.setContext(newContext);
      await setContext(newContext);
      _statusController.add(ShortcutStatus.contextAppended);
    }
  }

  /// Brings the app window to foreground.
  Future<void> bringToForeground() async {
    _log.info('Requesting bringToForeground');
    try {
      await _channel.invokeMethod(MethodChannelMethods.bringToForeground);
    } on Exception catch (e) {
      _log.warning('bringToForeground error: $e');
    }
  }

  /// Gives the parts that macOS draws, such as the bubble and the menus, the
  /// theme and the text size of the app. A [textScale] of 1 is the default
  /// size.
  Future<void> setAppearance({
    required ThemeMode themeMode,
    required double textScale,
  }) => _tryInvoke<void>(MethodChannelMethods.setAppearance, {
    'theme': themeMode.name,
    'textScale': textScale,
  });

  /// Gives the bubble beside the pointer its words, by the names that
  /// `BubbleTexts.swift` reads.
  Future<void> setBubbleTexts(Map<String, String> texts) =>
      _tryInvoke<void>(MethodChannelMethods.setBubbleTexts, texts);

  /// Whether the user has turned on "Reduce motion" in macOS.
  Future<bool> getReduceMotion() async =>
      await _tryInvoke<bool>(MethodChannelMethods.getReduceMotion) ?? false;

  /// Disposes of all stream controllers and cleans up resources.
  void dispose() {
    unawaited(_statusController.close());
    unawaited(_textCapturedController.close());
    unawaited(_variantsGeneratedController.close());
    unawaited(_rewriteCancelledController.close());
    unawaited(_failureController.close());
    unawaited(_styleTakenController.close());
    unawaited(_screenshotSkippedController.close());
    unawaited(_reduceMotionController.close());
    unawaited(_errorController.close());
    unawaited(_notEditableController.close());
    unawaited(_openSettingsController.close());
  }
}
