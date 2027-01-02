import 'dart:async';

import 'package:cupertino_http/cupertino_http.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_metadata.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_gate.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/keyboard_input_watchdog.dart';
import 'package:make_it_sound_natural/services/model_catalog_migration.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/motion_preference.dart';
import 'package:make_it_sound_natural/services/native_ui_sync.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/window_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_instant_look.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';
import 'package:make_it_sound_natural/widgets/app_still.dart';

final Logger _log = getLogger('main');

/// Application entry point.
///
/// Initializes logging, migrates settings, and sets up the shortcut service
/// before launching the app.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize logging
  setupLogging();

  // Lives as long as the app: typing can stop working at any point.
  KeyboardInputWatchdog().start();
  InputModality.ensureListening();

  final motion = MotionPreference();
  final appearance = AppearanceController();
  final account = await startShortcuts(() async {
    await appearance.load();
    await NativeUiSync(appearance: appearance).start();
  });
  await motion.load();

  runApp(MyApp(appearance: appearance, motion: motion));

  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await WindowService.show();
  // The launch has just asked Keychain. macOS would show its prompt again.
  if (account.hosted && !account.unknown && !account.deletionPending) {
    unawaited(account.refresh());
  }
}

/// Restores the route and prepares native UI before accepting key presses.
Future<HostedAccount> startShortcuts(Future<void> Function() prepareUi) async {
  // Migrate settings schema if needed
  final settingsService = SettingsService();
  final shortcutService = ShortcutService();
  Future<void> prepareByok() async {
    await settingsService.migrateIfNeeded();
    await ModelCatalogMigration().run();
    await shortcutService.syncByokSettings();
  }

  final account = HostedAccount(prepareByok: prepareByok);
  shortcutService.account = account;
  try {
    final initial =
        await account.readMode() ??
        await settingsService.initialProcessingMode();
    await shortcutService.syncDefaultVariant();
    if (initial == ProcessingMode.byok) await prepareByok();
    await account.configure(initial);
  } on Exception catch (error) {
    _log.warning('Failed to configure route: ${error.runtimeType}');
  }

  await prepareUi();
  if (account.configured) {
    await shortcutService.initialize();
    await shortcutService.syncShortcuts();
  }
  return account;
}

/// Root application widget.
class MyApp extends StatefulWidget {
  /// Creates the root application widget.
  const MyApp({super.key, this.appearance, this.motion});

  /// Loaded appearance preferences. Without them the app loads its own.
  final AppearanceController? appearance;

  /// Whether macOS asks for less motion. Without it the app asks macOS itself.
  final MotionPreference? motion;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppearanceController _appearanceController;
  late final MotionPreference _motion;
  // URLSession follows macOS proxy settings. The ephemeral session keeps the
  // authenticated list requests out of the system's persistent HTTP cache.
  final _discovery = ModelDiscovery(
    createClient: () => CupertinoClient.fromSessionConfiguration(
      URLSessionConfiguration.ephemeralSessionConfiguration(),
    ),
  );

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onDetach: () {
        final account = ShortcutService().account;
        if (account != null && account.signingIn) {
          unawaited(account.cancelSignIn());
        }
      },
    );
    ShortcutService().account?.addListener(_syncDiscovery);
    _syncDiscovery();
    _appearanceController = widget.appearance ?? AppearanceController();
    if (widget.appearance == null) unawaited(_appearanceController.load());
    _motion = widget.motion ?? MotionPreference();
    if (widget.motion == null) unawaited(_motion.load());
  }

  void _syncDiscovery() {
    final account = ShortcutService().account;
    if (account != null &&
        account.ready &&
        account.mode == ProcessingMode.byok) {
      _discovery.start();
    } else {
      _discovery.stop();
    }
  }

  @override
  void dispose() {
    ShortcutService().account?.removeListener(_syncDiscovery);
    _lifecycle.dispose();
    _discovery.dispose();
    if (widget.appearance == null) _appearanceController.dispose();
    if (widget.motion == null) _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _MotionScope(
      isReduced: _motion,
      child: ModelDiscoveryScope(
        discovery: _discovery,
        child: AnimatedBuilder(
          animation: _appearanceController,
          builder: (context, _) {
            final preferences = _appearanceController.preferences;
            return AppearanceScope(
              controller: _appearanceController,
              child: MaterialApp(
                title: AppMetadata.title,
                debugShowCheckedModeBanner: false,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                theme: AppTheme.light(
                  menuFontSize: preferences.menuFontSize,
                ),
                darkTheme: AppTheme.dark(
                  menuFontSize: preferences.menuFontSize,
                ),
                themeMode: _appearanceController.themeMode,
                // All parts change at once, as macOS does it.
                themeAnimationStyle: AnimationStyle.noAnimation,
                builder: (context, app) => AppInstantLook(
                  child: AppHueScope(
                    hue: AppPalette.of(context).neutral,
                    child: AppSinglePress(child: AppFocusGroup(child: app!)),
                  ),
                ),
                home: const OnboardingGate(),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Lets everything below know whether macOS asks for less motion.
class _MotionScope extends StatelessWidget {
  const _MotionScope({required this.isReduced, required this.child});

  final ValueListenable<bool> isReduced;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: isReduced,
    builder: (context, isReduced, child) =>
        AppStill(isStill: isReduced, child: child!),
    child: child,
  );
}
