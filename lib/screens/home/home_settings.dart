import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// Dismissing the setup prompt never enables rewrites.
enum ProviderSetup {
  /// Waiting for preferences or Keychain.
  checking,

  /// Show the setup prompt.
  missing,

  /// Setup is incomplete but the user has closed the prompt.
  dismissed,

  /// The selected model is visible and has a provider key.
  ready,
}

/// Settings displayed on Home, refreshed when the user returns from Settings.
class HomeSettings extends ChangeNotifier {
  /// Loads preferences and provider readiness from the same service.
  HomeSettings(this._settingsService);

  final SettingsService _settingsService;
  int _generation = 0;
  bool _isDisposed = false;
  Future<void> _lastCheck = Future<void>.value();
  bool _showsPrompt = false;

  /// Readiness of the active provider and visibility of the setup prompt.
  ProviderSetup setup = ProviderSetup.checking;

  /// Whether the setup prompt is on screen. It does not disappear while the
  /// setup is checked again.
  bool get showsSetupPrompt => _showsPrompt;

  /// Done when [setup] is known.
  Future<void> get checked => _lastCheck;

  /// Tone applied by the global shortcut.
  CorrectionVariantKind defaultVariant = AppDefaults.variant;

  /// Shortcut for rewriting selected text.
  String shortcut = AppDefaults.correctionShortcut;

  /// Shortcut for replacing context.
  String replaceShortcut = AppDefaults.replaceShortcut;

  /// Shortcut for appending context.
  String appendShortcut = AppDefaults.appendShortcut;

  /// Block rewrites while checking a potentially changed selection.
  Future<void> refresh() => _lastCheck = _refresh();

  Future<void> _refresh() async {
    final generation = ++_generation;
    if (setup != ProviderSetup.checking) {
      setup = ProviderSetup.checking;
      notifyListeners();
    }
    final variant = await _settingsService.getDefaultVariant();
    final correction = await _settingsService.getShortcut();
    final replace = await _settingsService.getReplaceShortcut();
    final append = await _settingsService.getAppendShortcut();
    if (generation != _generation) return;
    defaultVariant = variant;
    shortcut = correction;
    replaceShortcut = replace;
    appendShortcut = append;
    notifyListeners();

    var ready = false;
    try {
      ready = await _settingsService.hasReadyActiveProviderForRewrite();
    } on PlatformException catch (error) {
      getLogger('HomeSettings').warning('Provider setup check failed', error);
    }
    if (generation != _generation) return;
    setup = ready ? ProviderSetup.ready : ProviderSetup.missing;
    _showsPrompt = !ready;
    notifyListeners();
  }

  /// Hide the prompt until the next settings refresh.
  void dismissSetup() {
    setup = ProviderSetup.dismissed;
    _showsPrompt = false;
    notifyListeners();
  }

  /// Keep the selected tone in sync with the native shortcut. Returns false
  /// when it could not be saved. The tone goes back then.
  Future<bool> setDefaultVariant(CorrectionVariantKind variant) async {
    defaultVariant = variant;
    notifyListeners();
    try {
      await ShortcutService().setDefaultVariant(variant);
      await _settingsService.setDefaultVariant(variant);
      return true;
    } on Exception catch (error) {
      getLogger('HomeSettings').warning('Could not save the style', error);
    }
    final saved = await _settingsService.getDefaultVariant();
    // Another tone can be on its way already.
    if (!_isDisposed && defaultVariant == variant) {
      defaultVariant = saved;
      notifyListeners();
    }
    return false;
  }

  /// The active provider and its own words when it has rejected the key since
  /// [requestStart], otherwise null.
  Future<({String providerName, String message})?> authFailureSince(
    DateTime requestStart,
  ) async {
    final provider = await _settingsService.getProvider();
    final failure = await _settingsService.getProviderAuthFailure(provider);
    if (failure == null || failure.occurredAt.isBefore(requestStart)) {
      return null;
    }
    final entry = await ProviderCatalogService().providerById(provider);
    return (
      providerName: entry?.displayName ?? provider,
      message: failure.message,
    );
  }

  /// Find the preferred tone, falling back to the first available variant.
  Future<int> preferredVariantIndex(List<CorrectionVariant> variants) async {
    final preferred = await _settingsService.getDefaultVariant();
    final selectedIndex = variants.indexWhere(
      (variant) => variant.kind == preferred,
    );
    return selectedIndex == -1 ? 0 : selectedIndex;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _generation++;
    super.dispose();
  }
}
