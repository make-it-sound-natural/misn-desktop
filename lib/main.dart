import 'dart:async';

import 'package:cupertino_http/cupertino_http.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_metadata.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_gate.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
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

  // Migrate settings schema if needed
  final settingsService = SettingsService();
  await settingsService.migrateIfNeeded();
  await ModelCatalogMigration().run();

  // The first frame has the chosen theme already.
  final appearance = AppearanceController();
  await appearance.load();
  // Before the shortcuts are there: the first press shows the bubble at once.
  await NativeUiSync(appearance: appearance).start();

  // Initialize shortcut service and load saved settings
  final shortcutService = ShortcutService();
  await shortcutService.initialize();

  // Load and sync settings; may fail during startup race with native layer
  try {
    await shortcutService.loadAndSyncSettings();
  } on Exception catch (e) {
    _log.warning('Failed to sync settings on startup: ${e.runtimeType}', e);
  }

  final motion = MotionPreference();
  await motion.load();

  runApp(MyApp(appearance: appearance, motion: motion));

  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await WindowService.show();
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

  @override
  void initState() {
    super.initState();
    _discovery.start();
    _appearanceController = widget.appearance ?? AppearanceController();
    if (widget.appearance == null) unawaited(_appearanceController.load());
    _motion = widget.motion ?? MotionPreference();
    if (widget.motion == null) unawaited(_motion.load());
  }

  @override
  void dispose() {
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
