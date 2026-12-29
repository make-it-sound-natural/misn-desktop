import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/constants/shortcut_status.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';
import 'package:make_it_sound_natural/models/style_taken.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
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

/// What became of turning a screenshot context mode on. It has a failure when
/// native did not take the mode. Once `isOutdated` answers true, the user has
/// chosen again, and nothing more may follow from this.
typedef ScreenshotContextTurnOn = ({
  ScreenRecordingPermissionStatus status,
  PlatformException? failure,
  bool Function() isOutdated,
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

  final _screenshotContextTurnedOnController =
      StreamController<ScreenshotContextMode>.broadcast();

  /// Emits the screenshot context mode that waited for Screen Recording and is
  /// on now.
  Stream<ScreenshotContextMode> get screenshotContextTurnedOnStream =>
      _screenshotContextTurnedOnController.stream;

  final _accessibilityGrantedController = StreamController<void>.broadcast();

  /// Emits when the permission helper has seen that macOS gives Accessibility.
  Stream<void> get accessibilityGrantedStream =>
      _accessibilityGrantedController.stream;

  final _reduceMotionController = StreamController<bool>.broadcast();

  /// Emits when "Reduce motion" was turned on or off in macOS.
  Stream<bool> get reduceMotionStream => _reduceMotionController.stream;

  final _notEditableController = StreamController<String>.broadcast();

  /// Stream of messages when text cannot be edited.
  Stream<String> get notEditableStream => _notEditableController.stream;

  final _openSettingsController = StreamController<void>.broadcast();

  /// Stream that emits when settings should be opened.
  Stream<void> get openSettingsStream => _openSettingsController.stream;

  /// Counts the choices of a screenshot context mode. A look at macOS that
  /// began before the newest one must neither save nor send anything.
  int _screenshotChoices = 0;

  /// Completes once the screenshot context change that runs now is done. Null
  /// while none runs.
  Future<void>? _screenshotChange;

  final _nativeScreenshotMode = ValueNotifier<ScreenshotContextMode?>(null);

  /// The last mode that native has taken, and how often one has been sent.
  ScreenshotContextMode? _takenScreenshotMode;
  int _screenshotModeSends = 0;

  /// The screenshot context mode that native works with, from the moment it is
  /// sent, or null before native has been told one. Storage may lag behind it.
  ValueListenable<ScreenshotContextMode?> get nativeScreenshotContextMode =>
      _nativeScreenshotMode;

  // Singleton instance
  static final ShortcutService _instance = ShortcutService._internal();

  /// Initializes the shortcut service and registers global shortcuts.
  Future<void> initialize() =>
      _tryInvoke<void>(MethodChannelMethods.registerShortcut);

  /// Loads settings from storage and syncs them to the native layer.
  Future<void> loadAndSyncSettings() async {
    await syncSettings(account?.mode ?? ProcessingMode.byok);
  }

  /// The single account shared by the two application screens.
  HostedAccount? _account;
  String? _currentRun;
  String? _stoppedRun;
  int? _routeGeneration;

  /// Shared account. Invalidating a route invalidates its event stream.
  HostedAccount? get account => _account;
  set account(HostedAccount? value) {
    _account?.removeListener(_routeChanged);
    _account = value;
    _account?.addListener(_routeChanged);
    _routeChanged();
  }

  void _routeChanged() {
    if (_routeGeneration == account?.generation) return;
    _routeGeneration = account?.generation;
    _forgetRun();
    _lastCapturedText = null;
    _lastVariants = null;
  }

  void _forgetRun() {
    _currentRun = null;
    _stoppedRun = null;
    _askedProvider = null;
  }

  /// Sets the common shortcut preferences for either route.
  Future<void> syncSettings(ProcessingMode mode) async {
    await syncShortcuts();
    await syncDefaultVariant();
    if (mode == ProcessingMode.byok) await syncByokSettings();
  }

  /// Sets the preferred style without registering global shortcuts.
  Future<void> syncDefaultVariant() async {
    final defaultVariant = await SettingsService().getDefaultVariant();
    await _orLog(
      MethodChannelMethods.setDefaultVariant,
      () => setDefaultVariant(defaultVariant),
    );
  }

  /// Restores the direct provider without touching MISN.
  Future<void> syncByokSettings() async {
    // The legacy sync is best effort. A route switch must be confirmed even
    // if a preference update has failed, otherwise a stale route could run.
    if (account == null) return _restoreProvider();
    var failed = false;
    await runZoned(
      _restoreProvider,
      zoneValues: {
        _syncFailure: () => failed = true,
      },
    );
    if (failed) throw PlatformException(code: 'SYNC_FAILED');
  }

  static final _syncFailure = Object();

  Future<void> _restoreProvider() async {
    final settings = SettingsService();
    final (:provider, :model) = await settings.activeSelection();
    await setProvider(provider);

    await _readKey(settings.getApiKey());
    await _readKey(settings.getOpenRouterApiKey());
    await _readKey(settings.getAnthropicApiKey());

    // Load and sync context
    final context = await settings.getContext();
    if (context.isNotEmpty) {
      await setContext(context);
    }

    await setModel(provider: provider, model: model);

    final providerCatalog = ProviderCatalogService();
    final providerEntry = await providerCatalog.providerById(provider);
    if (providerEntry != null && !providerEntry.isBuiltIn) {
      await setCustomProviderConfig(
        provider: provider,
        baseUrl: providerEntry.baseUrl,
      );
      await _readKey(settings.getCustomProviderApiKey(provider));
    }

    // Load, restore, and sync screenshot context mode.
    await restoreScreenshotContextMode(settings);

    // Native keeps App context off until this sync.
    final appContext = await settings.getAccessibilityContextMode();
    await _orLog(
      MethodChannelMethods.setAccessibilityContextMode,
      () => setAccessibilityContextMode(appContext),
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

  /// Waits until the [key] of a provider is read. Native keeps every key that
  /// it reads, so it has no need to be told. A locked Keychain should not keep
  /// the other settings from native, and the key is read again later.
  Future<void> _readKey(Future<String> key) async {
    try {
      await key;
    } on PlatformException catch (e) {
      _log.warning('Could not read the key of a provider', e);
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
  ///
  /// When native fails, the next start syncs it. Also returns null, and saves
  /// and syncs nothing more, once the user has chosen meanwhile.
  Future<SavedScreenshotContext?> restoreScreenshotContextMode(
    SettingsService settings,
  ) async {
    final choice = _screenshotChoices;
    bool isOutdated() => choice != _screenshotChoices;
    // Read in turn, so that no earlier choice is still on its way to storage.
    final mode = await _inTurn(() => _chosenScreenshotContextMode(settings));
    final status = mode == ScreenshotContextMode.off
        ? null
        : await checkScreenRecordingPermission(mode);
    return _inTurn(() async {
      if (isOutdated()) return null;
      if (status == null) {
        await _syncScreenshotContextMode(ScreenshotContextMode.off);
        return null;
      }
      await _storeScreenshotContextMode(settings, mode, status, isOutdated);
      if (isOutdated()) return null;
      await _syncScreenshotContextMode(_activeMode(mode, status));
      return isOutdated() ? null : (mode: mode, status: status);
    });
  }

  /// Turns a waiting screenshot mode on once macOS has given Screen Recording,
  /// and tells [screenshotContextTurnedOnStream].
  Future<void> turnOnWaitingScreenshotContext() async {
    final settings = SettingsService();
    if (await settings.getPendingScreenshotContextMode() == null) return;
    final restored = await restoreScreenshotContextMode(settings);
    // Nothing is on when native has not taken the mode.
    if (restored?.status == ScreenRecordingPermissionStatus.granted &&
        nativeScreenshotContextMode.value == restored!.mode) {
      _screenshotContextTurnedOnController.add(restored.mode);
    }
  }

  Future<ScreenshotContextMode> _chosenScreenshotContextMode(
    SettingsService settings,
  ) async =>
      await settings.getPendingScreenshotContextMode() ??
      await settings.getScreenshotContextMode();

  /// Saves [mode] as the waiting one before macOS is asked, which may restart
  /// the app. Null drops the waiting mode.
  Future<void> setWaitingScreenshotContextMode(
    SettingsService settings,
    ScreenshotContextMode? mode,
  ) => _choose(
    (_) => mode == null
        ? settings.clearPendingScreenshotContextMode()
        : settings.setPendingScreenshotContextMode(mode),
  );

  /// Turns [mode] on, or lets it wait for the permission. The write before
  /// macOS is asked, the look at macOS and the save are one choice: once a
  /// newer one has come, this saves and sends nothing more and returns null.
  /// What the caller does afterwards has to ask the result's `isOutdated`.
  ///
  /// When native does not take the mode, [waitedBefore] waits again, unless
  /// [mode] itself has to wait.
  Future<ScreenshotContextTurnOn?> turnOnScreenshotContext(
    SettingsService settings,
    ScreenshotContextMode mode, {
    required ScreenshotContextMode? waitedBefore,
  }) async {
    // Each write counts as a choice, so the number is taken right after it.
    var choice = 0;
    bool isOutdated() => choice != _screenshotChoices;
    Future<void> write(Future<void> change) {
      choice = _screenshotChoices;
      return change;
    }

    // Saved first: macOS may restart the app when it gives the permission.
    await write(setWaitingScreenshotContextMode(settings, mode));
    if (isOutdated()) return null;
    final status = await checkScreenRecordingPermission(mode);
    if (isOutdated()) return null;
    PlatformException? failure;
    try {
      await write(saveScreenshotContextMode(settings, mode, status));
    } on PlatformException catch (error) {
      _log.warning('Could not save the screenshot context', error);
      failure = error;
      if (!isOutdated() && !status.isPending) {
        await write(setWaitingScreenshotContextMode(settings, waitedBefore));
      }
    }
    return isOutdated()
        ? null
        : (status: status, failure: failure, isOutdated: isOutdated);
  }

  /// Saves [mode] for a Screen Recording [status] and syncs native: granted
  /// turns it on, a missing permission keeps it pending, unsupported drops
  /// it. Pass [ScreenRecordingPermissionStatus.granted] to save Off.
  ///
  /// When native fails, this throws and saves nothing.
  Future<void> saveScreenshotContextMode(
    SettingsService settings,
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) => _choose(turnsOff: _turnsOff(mode, status), (isOutdated) async {
    await setScreenshotContextMode(_activeMode(mode, status));
    await _storeScreenshotContextMode(settings, mode, status, isOutdated);
  });

  /// Like [saveScreenshotContextMode], but also saves the mode when native
  /// fails. The next start syncs it then.
  Future<void> keepScreenshotContextMode(
    SettingsService settings,
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) => _choose(turnsOff: _turnsOff(mode, status), (isOutdated) async {
    await _storeScreenshotContextMode(settings, mode, status, isOutdated);
    if (isOutdated()) return;
    await _syncScreenshotContextMode(_activeMode(mode, status));
  });

  /// Makes a choice of the user in its turn. It outdates every look at macOS
  /// that has begun before, and every earlier choice: one that waits for its
  /// turn is dropped, and one that runs stops before its next step.
  ///
  /// With [turnsOff] native hears of Off before anything is awaited: the page
  /// shows Off already, and a rewrite may come before the choice is saved.
  Future<void> _choose(
    Future<void> Function(bool Function() isOutdated) change, {
    bool turnsOff = false,
  }) {
    final choice = ++_screenshotChoices;
    bool isOutdated() => choice != _screenshotChoices;
    if (turnsOff) {
      unawaited(_syncScreenshotContextMode(ScreenshotContextMode.off));
    }
    return _inTurn(() async {
      // Native may have heard of a newer Off already.
      if (!isOutdated()) await change(isOutdated);
    });
  }

  /// Whether saving [mode] for [status] leaves native without screenshots.
  bool _turnsOff(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) => _activeMode(mode, status) == ScreenshotContextMode.off;

  /// Runs one change of the screenshot context mode after another, through
  /// storage and native, so that the last one wins.
  Future<T> _inTurn<T>(Future<T> Function() change) async {
    while (_screenshotChange != null) {
      await _screenshotChange;
    }
    final done = Completer<void>();
    _screenshotChange = done.future;
    try {
      return await change();
    } finally {
      _screenshotChange = null;
      done.complete();
    }
  }

  Future<void> _syncScreenshotContextMode(ScreenshotContextMode mode) => _orLog(
    MethodChannelMethods.setScreenshotContextMode,
    () => setScreenshotContextMode(mode),
  );

  /// The mode that native works with.
  ScreenshotContextMode _activeMode(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) => status == ScreenRecordingPermissionStatus.granted
      ? mode
      : ScreenshotContextMode.off;

  Future<void> _storeScreenshotContextMode(
    SettingsService settings,
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
    bool Function() isOutdated,
  ) async {
    if (isOutdated()) return;
    await settings.setScreenshotContextMode(_activeMode(mode, status));
    if (isOutdated()) return;
    if (status.isPending) {
      await settings.setPendingScreenshotContextMode(mode);
    } else {
      await settings.clearPendingScreenshotContextMode();
    }
    // With Off, nothing is left for the helper to help with.
    if (mode == ScreenshotContextMode.off && !isOutdated()) {
      await closePermissionGuide(GuidedPermission.screenRecording);
    }
  }

  /// Checks if accessibility permissions are granted.
  Future<bool> checkAccessibilityPermissions() async =>
      await _tryInvoke<bool>(
        MethodChannelMethods.checkAccessibilityPermissions,
      ) ??
      false;

  /// Returns whether macOS has given [permission]. While it has not, native
  /// shows the helper for it, with [texts], in place of an open one.
  Future<bool> showPermissionGuide(
    GuidedPermission permission,
    Map<String, String> texts,
  ) async =>
      await _tryInvoke<bool>(MethodChannelMethods.showPermissionGuide, {
        'permission': permission.name,
        ...texts,
      }) ??
      false;

  /// Closes the helper for [permission]. One for another permission stays.
  Future<void> closePermissionGuide(GuidedPermission permission) =>
      _tryInvoke<void>(MethodChannelMethods.closePermissionGuide, {
        'permission': permission.name,
      });

  /// Replaces this app's own previous paste in the app the text came from.
  ///
  /// Returns false when the native side declined — no tracked app, nothing
  /// pasted by us, or the field has changed since — in which case the text is
  /// only on the clipboard.
  Future<bool> replaceTextInOriginalApp(String text) async =>
      await _tryInvoke<bool>(
        MethodChannelMethods.replaceTextInOriginalApp,
        text,
      ) ??
      false;

  /// Generates variants using the native background service.
  ///
  /// Returns the raw content string (which contains the marked variants).
  ///
  /// Throws a [PlatformException]. Its details are the [RewriteFailure], or
  /// its code is [MethodChannelMethods.cancelledCode] when the rewrite was
  /// stopped or a newer one has taken its place.
  Future<String> generateVariants(String text) async {
    // Nobody waits for it when the rewrite fails.
    _forgetRun();
    final active = account;
    final generation = active?.generation;
    if (active != null && !active.ready) {
      throw PlatformException(code: MethodChannelMethods.cancelledCode);
    }
    final provider = active?.hosted ?? false
        ? null
        : (SettingsService().getProvider()..ignore());
    try {
      final result = await _channel.invokeMethod<String>(
        MethodChannelMethods.generateVariants,
        active == null
            ? text
            : {
                'text': text,
                'mode': active.mode.name,
                'generation': generation,
              },
      );
      if (result == null) {
        // No body and no error is still a failed run. Treating it as success
        // would clear the auth-failure record the native side just wrote and
        // hand the caller an empty string to parse into blank variants.
        throw PlatformException(code: 'EMPTY_RESPONSE');
      }
      // Only a real response proves that the stored credentials still work,
      // and only those of the provider that was asked.
      if (active?.generation != generation) {
        throw PlatformException(code: MethodChannelMethods.cancelledCode);
      }
      if (provider != null) {
        await SettingsService().clearProviderAuthFailure(await provider);
      }
      return result;
    } on PlatformException catch (e) {
      if (e.code == MethodChannelMethods.cancelledCode) rethrow;
      _log.warning('Failed to generate variants: ${e.code}', e);
      // Without a message the screen has words of its own.
      if (active?.generation != generation) {
        throw PlatformException(code: MethodChannelMethods.cancelledCode);
      }
      final failure = await _readFailure(e.details, message: e.message ?? '');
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
  Future<void> cancelRewrite() {
    _forgetRun();
    return _tryInvoke<void>(MethodChannelMethods.cancelRewrite);
  }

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
    if (_currentRun != null && _askedProvider == null) return;
    final provider = _askedProvider ?? SettingsService().getProvider();
    await SettingsService().clearProviderAuthFailure(await provider);
  }

  /// Calls native. When that fails, the result is null and the log says why.
  Future<T?> _tryInvoke<T>(String method, [Object? arguments]) =>
      _orLog(method, () => _channel.invokeMethod<T>(method, arguments));

  /// Tells native something. When that fails, the result is false and the log
  /// says why.
  Future<bool> _isDone(String method, [Object? arguments]) async =>
      await _orLog(method, () async {
        await _channel.invokeMethod<void>(method, arguments);
        return true;
      }) ??
      false;

  /// The result of [call], which calls [method] of native, or null when native
  /// fails. Then the log says why.
  Future<T?> _orLog<T>(String method, Future<T?> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      (Zone.current[_syncFailure] as VoidCallback?)?.call();
      _log.warning('$method failed: ${e.code}', e);
    } on MissingPluginException catch (e) {
      (Zone.current[_syncFailure] as VoidCallback?)?.call();
      _log.warning('$method is not available', e);
    }
    return null;
  }

  /// Sets the API provider in the native layer.
  Future<void> setProvider(String provider) async {
    _log.info('Sending setProvider to native: $provider');
    await _tryInvoke<void>(MethodChannelMethods.setProvider, provider);
  }

  /// Tells native the address of a provider that the user has added. Native
  /// keeps the key that it has read.
  Future<void> setCustomProviderConfig({
    required String provider,
    required String baseUrl,
  }) => _tryInvoke<void>(MethodChannelMethods.setCustomProviderConfig, {
    'provider': provider,
    'baseUrl': baseUrl,
  });

  /// Sets the user context in the native layer.
  Future<void> setContext(String context) =>
      _tryInvoke<void>(MethodChannelMethods.setContext, context);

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
    final effort = await settings.getReasoningEffort();
    await _orLog(
      MethodChannelMethods.setReasoningEffort,
      () => setReasoningEffort(effort, provider: provider),
    );
    final speed = await settings.getRequestSpeed();
    await _orLog(
      MethodChannelMethods.setRequestSpeed,
      () => setRequestSpeed(speed, provider: provider),
    );
  }

  /// Sets the LLM model in the native layer, with the reasoning and speed
  /// the [provider] supports.
  Future<void> setModel({
    required String provider,
    required String model,
  }) async {
    _log.info('Sending setModel to native: $model');
    await _tryInvoke<void>(MethodChannelMethods.setModel, model);
    await _syncRequestSettings(provider);
  }

  /// Sets the default variant in the native layer. Throws when
  /// native fails.
  Future<void> setDefaultVariant(CorrectionVariantKind variant) =>
      _channel.invokeMethod<void>(
        MethodChannelMethods.setDefaultVariant,
        variant.wireValue,
      );

  /// Sets screenshot context mode in the native layer. Throws when
  /// native fails.
  Future<void> setScreenshotContextMode(ScreenshotContextMode mode) async {
    final send = ++_screenshotModeSends;
    _nativeScreenshotMode.value = mode;
    try {
      await _channel.invokeMethod<void>(
        MethodChannelMethods.setScreenshotContextMode,
        mode.value,
      );
      _takenScreenshotMode = mode;
    } on Exception {
      // A newer send has the last word.
      if (send == _screenshotModeSends) {
        _nativeScreenshotMode.value = _takenScreenshotMode;
      }
      rethrow;
    }
  }

  /// Sets App context (Accessibility) mode in the native layer. Throws when
  /// native fails.
  Future<void> setAccessibilityContextMode(AccessibilityContextMode mode) =>
      _channel.invokeMethod<void>(
        MethodChannelMethods.setAccessibilityContextMode,
        mode.value,
      );

  /// Checks Screen Recording permission without showing a prompt. Off needs
  /// none. When native does not answer, the user has to look in System
  /// Settings.
  Future<ScreenRecordingPermissionStatus> checkScreenRecordingPermission(
    ScreenshotContextMode mode,
  ) async {
    if (mode == ScreenshotContextMode.off) {
      return ScreenRecordingPermissionStatus.granted;
    }
    final answer = await _tryInvoke<Map<Object?, Object?>>(
      MethodChannelMethods.checkScreenRecordingPermission,
      mode.value,
    );
    return ScreenRecordingPermissionStatus.fromValue(
      answer?['status'] as String?,
    );
  }

  /// Sets the custom prompt template in the native layer.
  Future<void> setCustomPrompt(String prompt) async {
    _log.info('Sending setCustomPrompt to native (length: ${prompt.length})');
    await _tryInvoke<void>(MethodChannelMethods.setCustomPrompt, prompt);
  }

  /// Sets the active target profile in the native layer.
  Future<void> setTargetProfile(
    TargetProfile? profile, {
    required bool selectionRequired,
  }) async {
    _log.info(
      'Sending setTargetProfile to native: ${profile?.id ?? 'none'}, '
      'selectionRequired=$selectionRequired',
    );
    await _tryInvoke<void>(MethodChannelMethods.setTargetProfile, {
      'id': profile?.id,
      'instruction': profile?.instruction,
      'selectionRequired': selectionRequired,
    });
  }

  /// Gets the default prompt template from the native layer.
  Future<String> getDefaultPrompt() async =>
      await _tryInvoke<String>(MethodChannelMethods.getDefaultPrompt) ?? '';

  /// Reads the persisted diagnostics switch from native.
  Future<bool> getDiagnosticsEnabled() async =>
      await _tryInvoke<bool>(MethodChannelMethods.getDiagnosticsEnabled) ??
      false;

  /// Updates the native switch, returning false if the folder cannot be made.
  Future<bool> setDiagnosticsEnabled({required bool enabled}) =>
      _isDone(MethodChannelMethods.setDiagnosticsEnabled, enabled);

  /// Asks native to create and open the diagnostics folder in Finder,
  /// returning false if the folder cannot be made.
  Future<bool> showDiagnosticsFolder() =>
      _isDone(MethodChannelMethods.showDiagnosticsFolder);

  /// Whether there are logs or request records to delete.
  ///
  /// Without an answer there may be some, so nobody is kept from deleting
  /// them.
  Future<bool> hasDiagnostics() async =>
      await _tryInvoke<bool>(MethodChannelMethods.hasDiagnostics) ?? true;

  /// Deletes local request records, returning false if native reports an error.
  Future<bool> deleteDiagnostics() =>
      _isDone(MethodChannelMethods.deleteDiagnostics);

  /// Temporarily disables global shortcuts (e.g., during shortcut recording).
  Future<void> disableShortcuts() async {
    _log.info('Sending disableShortcuts to native');
    await _tryInvoke<void>(MethodChannelMethods.disableShortcuts);
  }

  /// Re-enables global shortcuts.
  Future<void> enableShortcuts() async {
    _log.info('Sending enableShortcuts to native');
    await _tryInvoke<void>(MethodChannelMethods.enableShortcuts);
  }

  /// Updates the correction shortcut.
  Future<void> updateShortcut(String shortcut) =>
      _sendShortcut(MethodChannelMethods.updateShortcut, shortcut);

  /// Updates the replace context shortcut.
  Future<void> updateReplaceShortcut(String shortcut) =>
      _sendShortcut(MethodChannelMethods.updateReplaceShortcut, shortcut);

  /// Updates the append context shortcut.
  Future<void> updateAppendShortcut(String shortcut) =>
      _sendShortcut(MethodChannelMethods.updateAppendShortcut, shortcut);

  /// Only what native refuses ends here. [syncShortcuts] lets everything else
  /// through, after it has given the shortcuts their keys back.
  Future<void> _sendShortcut(String method, String shortcut) async {
    _log.info('Sending $method to native: $shortcut');
    try {
      await _channel.invokeMethod<void>(method, shortcut);
    } on PlatformException catch (e) {
      _log.warning('$method failed: ${e.code}', e);
    }
  }

  /// Asks native whether [shortcut] can be used.
  ///
  /// `takenBy` is what uses it already. It is null when the
  /// shortcut cannot be used for another reason.
  Future<({bool isValid, ShortcutOwner? takenBy})> validateShortcut(
    String shortcut,
  ) async {
    final answer = await _tryInvoke<Object>(
      MethodChannelMethods.validateShortcut,
      shortcut,
    );
    return switch (answer) {
      {'isValid': true} => (isValid: true, takenBy: null),
      {'takenBy': final name} => (
        isValid: false,
        takenBy: ShortcutOwner.fromName(name),
      ),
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
    final raw = call.arguments;
    final event = raw is Map ? raw : null;
    final id = event?['runId'] as String?;
    final active = account;
    if (id != null) {
      if (active == null ||
          !active.ready ||
          event?['generation'] != active.generation ||
          event?['mode'] != active.mode.name) {
        return;
      }
      if (call.method == MethodChannelMethods.onShortcutStarted ||
          call.method == MethodChannelMethods.onTextCaptured) {
        _currentRun = id;
        _stoppedRun = null;
        if (call.method == MethodChannelMethods.onTextCaptured) {
          _lastVariants = null;
        }
        final provider = event?['provider'] as String?;
        _askedProvider = !active.hosted && provider != null
            ? Future.value(provider)
            : null;
      } else if (id != _currentRun &&
          !(id == _stoppedRun &&
              call.method == MethodChannelMethods.onRewriteFailed)) {
        return;
      }
    }
    final value = id == null ? raw : event?['value'];
    switch (call.method) {
      case MethodChannelMethods.onShortcutStarted:
        return;
      case MethodChannelMethods.accountChanged:
        account?.applySnapshot(call.arguments as Map<Object?, Object?>);
      case MethodChannelMethods.storeContext:
        if (call.arguments is Map) {
          final args = call.arguments as Map;
          final text = args['text'] as String;
          final replace = args['replace'] as bool;
          await _handleStoreContext(text, replace);
        }
      case MethodChannelMethods.onStatusChanged:
        if (value is String) {
          final status = ShortcutStatus.fromString(value);
          if (status != null) {
            _statusController.add(status);
          }
        }
      case MethodChannelMethods.onTextCaptured:
        if (value is String) {
          if (id == null) {
            _askedProvider = SettingsService().getProvider()..ignore();
          }
          _lastCapturedText = value;
          _textCapturedController.add(_lastCapturedText!);
        }
      case MethodChannelMethods.onVariantsGenerated:
        if (value is String) {
          _lastVariants = value;
          _variantsGeneratedController.add(_lastVariants!);
          await _clearFailureOfAskedProvider();
        }
      case MethodChannelMethods.onRewriteStopped:
        _stoppedRun = _currentRun;
        _currentRun = null;
        _rewriteCancelledController.add(null);
      case MethodChannelMethods.onRewriteFailed:
        final failure = await _readFailure(event ?? value);
        if (id != null && id != _currentRun && id != _stoppedRun) return;
        _forgetRun();
        unawaited(bringToForeground());
        _failureController.add(failure);
      case MethodChannelMethods.onStyleTaken:
        if (raw is Map) _handleStyleTaken(raw);
      case MethodChannelMethods.onScreenshotSkipped:
        _screenshotSkippedController.add(
          ScreenshotSkipReason.fromName(value),
        );
      case MethodChannelMethods.onScreenRecordingGranted:
        await turnOnWaitingScreenshotContext();
      case MethodChannelMethods.onAccessibilityGranted:
        _accessibilityGrantedController.add(null);
      case MethodChannelMethods.onPermissionGuideDismissed:
        await PermissionTrip.end();
      case MethodChannelMethods.onSuccess:
        _statusController.add(ShortcutStatus.success);
      case MethodChannelMethods.onNotEditable:
        if (value is String) {
          _notEditableController.add(value);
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
    await _tryInvoke<void>(MethodChannelMethods.bringToForeground);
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
}
