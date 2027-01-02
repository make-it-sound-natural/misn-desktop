import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// Why the chosen model cannot rewrite anything right now.
enum AiProviderProblem {
  /// The provider has refused the saved key.
  keyRejected,

  /// No model is chosen, or the chosen one is hidden.
  modelMissing,

  /// The provider of the chosen model has no key.
  keyMissing,

  /// macOS does not hand out the keys.
  keychainLocked,
}

/// What the list of sections shows about them: their problems and the colour
/// of the default style.
///
/// Every section saves its own settings and calls [refresh] afterwards. That a
/// rewrite has brought to light a refused key, or a good one, it hears itself.
class SettingsStatus extends ChangeNotifier {
  /// Nothing is known before the first [refresh].
  SettingsStatus() {
    _route = _shortcutService.account?.mode;
    _shortcutService.account?.addListener(_routeChanged);
    _authFailures = SettingsService.authFailureChanges.listen(
      (_) => unawaited(refresh()),
    );
    _turnedOn = _shortcutService.screenshotContextTurnedOnStream.listen(
      (_) => unawaited(refresh()),
    );
    _lifecycle = AppLifecycleListener(
      onHide: _stopAsking,
      onShow: () {
        if (hasAccess == false) unawaited(checkAccess());
      },
    );
  }

  /// How often a missing Accessibility permission is looked up again. The
  /// user gives it in System Settings, and macOS tells nobody about it.
  static const Duration accessInterval = Duration(seconds: 2);

  final SettingsService _settingsService = SettingsService();
  final ShortcutService _shortcutService = ShortcutService();
  late final StreamSubscription<void> _authFailures;
  late final StreamSubscription<ScreenshotContextMode> _turnedOn;
  late final AppLifecycleListener _lifecycle;
  int _generation = 0;
  Timer? _accessTimer;
  bool _isDisposed = false;

  /// What keeps the chosen model from working, or null.
  AiProviderProblem? aiProviderProblem;

  /// Whether a screenshot mode waits for the Screen Recording permission.
  bool isScreenshotWaiting = false;

  /// Whether macOS has given Accessibility, or null before the first answer.
  bool? hasAccess;

  /// The style that is pasted right away.
  CorrectionVariantKind defaultVariant = AppDefaults.variant;

  ProcessingMode? _route;

  void _routeChanged() {
    final mode = _shortcutService.account?.mode;
    if (_route == mode) return;
    _route = mode;
    unawaited(refresh());
  }

  /// Reads everything again.
  Future<void> refresh() async {
    final generation = ++_generation;
    final mode = _shortcutService.account?.mode;
    final problem = mode == null || mode == ProcessingMode.byok
        ? await _readProviderProblem()
        : null;
    final pendingMode = await _settingsService
        .getPendingScreenshotContextMode();
    final variant = await _settingsService.getDefaultVariant();
    if (_isDisposed || generation != _generation) return;
    aiProviderProblem = problem;
    isScreenshotWaiting =
        pendingMode != null && (mode == null || mode == ProcessingMode.byok);
    defaultVariant = variant;
    notifyListeners();
    await checkAccess();
  }

  /// Asks macOS for the Accessibility permission. While it is missing and the
  /// window can be seen, this goes on by itself.
  Future<bool> checkAccess() async {
    final isTrusted = await _shortcutService.checkAccessibilityPermissions();
    if (_isDisposed) return isTrusted;
    if (isTrusted || _isHidden) {
      _stopAsking();
    } else {
      _accessTimer ??= Timer.periodic(
        accessInterval,
        (_) => unawaited(checkAccess()),
      );
    }
    if (hasAccess != isTrusted) {
      hasAccess = isTrusted;
      notifyListeners();
    }
    return isTrusted;
  }

  /// A closed window is only hidden, and the settings stay open in it.
  bool get _isHidden =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden;

  void _stopAsking() {
    _accessTimer?.cancel();
    _accessTimer = null;
  }

  Future<AiProviderProblem?> _readProviderProblem() async {
    final (:provider, :model) = await _settingsService.activeSelection();
    if (model.isEmpty) return AiProviderProblem.modelMissing;
    if (await _settingsService.getProviderAuthFailure(provider) != null) {
      return AiProviderProblem.keyRejected;
    }
    try {
      return await _settingsService.hasApiKey(provider)
          ? null
          : AiProviderProblem.keyMissing;
    } on PlatformException catch (error) {
      getLogger('SettingsStatus').warning('Provider key check failed', error);
      return AiProviderProblem.keychainLocked;
    }
  }

  @override
  void dispose() {
    _shortcutService.account?.removeListener(_routeChanged);
    _isDisposed = true;
    unawaited(_authFailures.cancel());
    unawaited(_turnedOn.cancel());
    _lifecycle.dispose();
    _stopAsking();
    super.dispose();
  }
}

/// Hands the status of the settings to the list of sections and to their
/// pages.
class SettingsStatusScope extends InheritedNotifier<SettingsStatus> {
  /// Creates the scope.
  const SettingsStatusScope({
    required SettingsStatus status,
    required super.child,
    super.key,
  }) : super(notifier: status);

  /// The status, or null for a page that is shown by itself. The widget is
  /// built again when it changes.
  static SettingsStatus? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SettingsStatusScope>()
      ?.notifier;

  /// The same without building the widget again: for [SettingsStatus.refresh]
  /// after a change.
  static SettingsStatus? maybeRead(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SettingsStatusScope>()?.notifier;
}
