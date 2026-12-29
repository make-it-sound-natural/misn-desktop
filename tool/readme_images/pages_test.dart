// Draws the pages of the app for the pictures of the README, with the real
// widgets and an invented user. Runs inside `flutter test`, see draw.sh.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_instant_look.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the pages go.
final String out = Platform.environment['PAGES_FOLDER']!;

/// The channel to the native side.
const channel = MethodChannel('com.makeitsoundnatural/shortcut');

/// The invented texts, see texts.json.
final Map<String, Object?> texts =
    jsonDecode(
          File(Platform.environment['PAGES_TEXTS']!).readAsStringSync(),
        )
        as Map<String, Object?>;

/// Loads the bundled font and the fonts of macOS that draw the signs of keys.
Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(File(file).readAsBytes().then(ByteData.sublistView));
    }
    return loader.load();
  }

  const fonts = '/System/Library/Fonts';
  await load('Rubik', [
    for (final w in ['Regular', 'Medium', 'SemiBold'])
      'assets/fonts/Rubik-$w.ttf',
  ]);
  await load('.AppleSystemUIFont', ['$fonts/SFNS.ttf']);
  await load('Lucida Grande', ['$fonts/LucidaGrande.ttc']);
}

/// The settings of an invented user.
final Map<String, Object> preferences = <String, Object>{
  'api_provider': 'openai',
  'openai_model': 'gpt-6.1-terra',
  'target_profile_selection_confirmed': true,
  'target_profile_selected_id': 'americanEnglish',
  'onboarding_completed': true,
  'user_context': texts['context']! as String,
};

/// The native side: it has keys (the value is never shown) and one answer.
Future<Object?> native(MethodCall call) async => switch (call.method) {
  'checkAccessibilityPermissions' => true,
  'getStoredApiKey' || 'getStoredAnthropicApiKey' => 'saved',
  'getStoredOpenRouterApiKey' => '',
  'getDiagnosticsEnabled' => false,
  'generateVariants' => [
    for (final style in ['Balanced', 'Casual', 'Formal', 'Concise'])
      '---${style.toUpperCase()}---\n${(texts['styles']! as Map)[style]}',
  ].join('\n'),
  _ => null,
};

/// The app as main.dart builds it, around [page].
Widget appWith(AppearanceController appearance, Widget page) =>
    ModelDiscoveryScope(
      discovery: ModelDiscovery(
        createClient: () =>
            MockClient((_) async => http.Response('offline', 503)),
      ),
      child: AppearanceScope(
        controller: appearance,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light(
            menuFontSize: appearance.preferences.menuFontSize,
          ),
          themeAnimationStyle: AnimationStyle.noAnimation,
          builder: (context, app) => AppInstantLook(
            child: AppHueScope(
              hue: AppPalette.of(context).neutral,
              child: AppSinglePress(child: AppFocusGroup(child: app!)),
            ),
          ),
          home: page,
        ),
      ),
    );

/// Waits until nothing moves.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 300; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (!tester.binding.hasScheduledFrame) return;
  }
}

/// Saves [page] as `name.png`, two pixels for each point, after [act].
void picture(
  String name,
  Widget Function() page, {
  required Size size,
  Future<void> Function(WidgetTester tester)? act,
}) => testWidgets(name, (tester) async {
  // Tests draw blocks instead of shadows.
  debugDisableShadows = false;
  try {
    await tester.runAsync(loadFonts);
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = size * 2;
    addTearDown(tester.view.reset);
    // This runs as a test, only outside of the folder `test`.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(preferences);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      native,
    );
    await ShortcutService().initialize();
    final appearance = AppearanceController();
    addTearDown(appearance.dispose);
    await appearance.load();
    final shown = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: shown, child: appWith(appearance, page())),
    );
    await settle(tester);
    await act?.call(tester);
    await settle(tester);
    final boundary =
        shown.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  } finally {
    debugDisableShadows = true;
  }
});

void main() {
  picture(
    'page-rewrite',
    () => const HomeScreen(),
    size: const Size(1080, 720),
    act: (tester) async {
      final field = find.descendant(
        of: find.byKey(const Key('rewrite-source')),
        matching: find.byType(TextField),
      );
      tester.widget<TextField>(field).controller!.text =
          texts['draft']! as String;
      await settle(tester);
      await tester.tap(find.byKey(const Key('rewrite-process')));
    },
  );
  picture(
    'page-settings',
    () => const SettingsScreen(),
    size: const Size(1080, 955),
  );
}
