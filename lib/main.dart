import 'dart:async';

import 'package:cupertino_http/cupertino_http.dart';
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
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/window_service.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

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

  // Initialize shortcut service and load saved settings
  final shortcutService = ShortcutService();
  await shortcutService.initialize();

  // Load and sync settings; may fail during startup race with native layer
  try {
    await shortcutService.loadAndSyncSettings();
  } on Exception catch (e) {
    _log.warning('Failed to sync settings on startup: ${e.runtimeType}', e);
  }

  // The first frame has the chosen theme already.
  final appearance = AppearanceController();
  await appearance.load();

  runApp(MyApp(appearance: appearance));

  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await WindowService.show();
}

/// Root application widget.
class MyApp extends StatefulWidget {
  /// Creates the root application widget.
  const MyApp({super.key, this.appearance});

  /// Loaded appearance preferences. Without them the app loads its own.
  final AppearanceController? appearance;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppearanceController _appearanceController;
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
  }

  @override
  void dispose() {
    _discovery.dispose();
    _appearanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ModelDiscoveryScope(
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
              home: const OnboardingGate(),
            ),
          );
        },
      ),
    );
  }
}
