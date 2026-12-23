import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/home/home_news.dart';
import 'package:make_it_sound_natural/screens/home/home_settings.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_controller.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The four variants of [word], as the native side sends them.
String markedVariants(String word) =>
    '---BALANCED---\n$word balanced\n---CASUAL---\n$word casual\n'
    '---FORMAL---\n$word formal\n---CONCISE---\n$word concise';

/// Preferences of somebody who has set everything up.
const Map<String, Object> readyPreferences = {
  'api_provider': 'openrouter',
  'openai_model': 'acme/writer',
  'llm_custom_models': ['{"provider":"openrouter","slug":"acme/writer"}'],
  'target_profile_selection_confirmed': true,
  'target_profile_selected_id': 'americanEnglish',
};

/// Plays the native side of the app for one test.
class FakeNative {
  /// Answers every call until the test ends.
  FakeNative() {
    _messenger.setMockMethodCallHandler(_channel, _answer);
    addTearDown(() => _messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel(MethodChannelMethods.channelName);

  static TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Names of the calls, the oldest one first.
  final List<String> calls = [];

  /// Rewrites a text.
  Future<String> Function(String text) generate = (text) async =>
      markedVariants(text);

  /// Answers to other calls.
  final Map<String, Object?> answers = {
    MethodChannelMethods.checkAccessibilityPermissions: true,
    MethodChannelMethods.getStoredOpenRouterApiKey: 'key',
    MethodChannelMethods.replaceTextInOriginalApp: true,
  };

  Future<Object?> _answer(MethodCall call) async {
    calls.add(call.method);
    return call.method == MethodChannelMethods.generateVariants
        ? generate(call.arguments as String)
        : answers[call.method];
  }

  /// Sends what the native side reports.
  Future<void> report(String method, [Object? arguments]) =>
      _messenger.handlePlatformMessage(
        MethodChannelMethods.channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );
}

/// A controller of the main screen without the screen.
class TestRewrite {
  TestRewrite._(this.native, this.source, this.settings);

  /// Creates it with a provider that is ready.
  static Future<TestRewrite> create() async {
    SharedPreferences.setMockInitialValues(readyPreferences);
    final native = FakeNative();
    final settings = HomeSettings(SettingsService());
    await settings.refresh();
    final test = TestRewrite._(native, TextEditingController(), settings);
    addTearDown(test._dispose);
    return test;
  }

  /// The other side.
  final FakeNative native;

  /// The text to rewrite.
  final TextEditingController source;

  /// Default style and shortcuts.
  final HomeSettings settings;

  /// What the controller has told.
  final List<HomeNews> news = [];

  /// The controller. It does not listen to the shortcut.
  late final RewriteController controller = RewriteController(
    settings: settings,
    source: source,
    onNews: news.add,
  );

  /// Rewrites [text] and waits for the results.
  Future<void> run(String text) {
    source.text = text;
    return controller.toggle();
  }

  void _dispose() {
    controller.dispose();
    settings.dispose();
    source.dispose();
  }
}

/// Shows [child] as the app shows its screens.
Future<void> pumpInApp(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1180, 720),
  double menuFontSize = AppDefaults.menuFontSize,
  TextDirection? textDirection,
  Locale? locale,
  bool isMotionReduced = false,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(menuFontSize: menuFontSize),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      builder: (context, app) {
        final media = MediaQuery.of(
          context,
        ).copyWith(disableAnimations: isMotionReduced);
        return MediaQuery(
          data: media,
          child: textDirection == null
              ? app!
              : Directionality(textDirection: textDirection, child: app!),
        );
      },
      home: child,
    ),
  );
  await tester.pump();
}

/// Presses [key] while [holding] another one.
Future<void> pressWith(
  WidgetTester tester,
  LogicalKeyboardKey holding,
  LogicalKeyboardKey key, {
  PhysicalKeyboardKey? physicalKey,
}) async {
  // Without the platform the test looks for the keys of an Android phone.
  const platform = 'macos';
  await tester.sendKeyDownEvent(holding, platform: platform);
  await tester.sendKeyEvent(key, physicalKey: physicalKey, platform: platform);
  await tester.sendKeyUpEvent(holding, platform: platform);
}

/// The variants on the clipboard, collected while a test runs.
List<String> collectClipboard() {
  final texts = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            texts.add(
              (call.arguments as Map<Object?, Object?>)['text']! as String,
            );
          }
          return null;
        });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return texts;
}
