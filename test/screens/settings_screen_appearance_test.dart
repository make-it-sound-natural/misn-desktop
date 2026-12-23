import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/main.dart';
import 'package:make_it_sound_natural/screens/home/run_button.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      OnboardingService.completedKey: true,
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(MethodChannelMethods.channelName),
          (call) async {
            if (call.method == 'getAutomaticUpdateChecks') return true;
            if (call.method == 'getLastUpdateCheck') return null;
            if (call.method == 'getAppVersion') {
              return {'version': '1.0.0', 'build': '1'};
            }
            return null;
          },
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(MethodChannelMethods.channelName),
          null,
        );
  });

  Future<void> pumpAppearance(
    WidgetTester tester, {
    Brightness system = Brightness.light,
  }) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = system;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    // Model the native window behind Flutter. A transparent scaffold lets
    // this color show through even when the app overrides system brightness.
    await tester.pumpWidget(
      ColoredBox(
        color: system == Brightness.light ? Colors.white : Colors.black,
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-openSettings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settingsNav-appearance')));
    await tester.pumpAndSettle();
  }

  for (final system in Brightness.values) {
    for (final mode in ThemeMode.values) {
      testWidgets('${mode.name} theme on ${system.name} macOS', (tester) async {
        await pumpAppearance(tester, system: system);

        Future<void> select(ThemeMode choice) async {
          await tester.tap(find.byKey(Key('appearanceTheme-${choice.name}')));
          await tester.pumpAndSettle();
        }

        // Exercise returning to System from an explicit override.
        if (mode == ThemeMode.system) {
          await select(
            system == Brightness.light ? ThemeMode.dark : ThemeMode.light,
          );
        }
        await select(mode);
        final dark =
            mode == ThemeMode.dark ||
            (mode == ThemeMode.system && system == Brightness.dark);
        final palette = dark ? AppPalette.dark : AppPalette.light;
        final background = palette.page;
        final muted = palette.dim;
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await _expectLabelColors(
          tester,
          'Theme and text size.',
          muted,
          background,
        );

        await tester.tap(find.text('Rewrite'));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(const _RewriteContrast()));
        await _expectLabelColors(
          tester,
          'Text to improve',
          muted,
          palette.mute,
        );
        for (final key in ['⌘', '↵']) {
          await _expectLabelColors(
            tester,
            key,
            palette.ink,
            palette.mute,
            within: RunButton,
          );
        }
      });
    }
  }

  testWidgets('opens Appearance settings from sidebar', (tester) async {
    await pumpAppearance(tester);

    expect(find.text('Appearance'), findsWidgets);
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Menu font size'), findsOneWidget);
    expect(find.text('Editor font size'), findsOneWidget);
    expect(find.text('Reset Appearance'), findsWidgets);
  });

  testWidgets('a new theme is there at once', (tester) async {
    await pumpAppearance(tester);
    await tester.tap(find.byKey(const Key('appearanceTheme-light')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('appearanceTheme-dark')));
    await tester.pump();

    final label = tester.renderObject<RenderParagraph>(
      find.text('Reset Appearance'),
    );
    expect(label.text.style?.color, AppPalette.dark.orange.ink);
  });

  testWidgets('persists theme and font sizes', (tester) async {
    await pumpAppearance(tester);

    await tester.tap(find.byKey(const Key('appearanceTheme-dark')));
    await tester.pumpAndSettle();
    Future<void> slideBelowTheEnd(String slider, int steps) async {
      await tester.tap(find.byKey(Key(slider)));
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      for (var i = 0; i < steps; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      }
      await tester.pumpAndSettle();
    }

    await slideBelowTheEnd('appearance-menuFontSize', 3);
    await slideBelowTheEnd('appearance-editorFontSize', 5);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AppDefaults.appearancePreferencesKey);
    expect(raw, contains('dark'));
    expect(raw, contains('17'));
    expect(raw, contains('19'));
  });
}

// Flutter samples a 4 px margin and mistakes this short keycap's border
// for its glyphs. Check its text bounds directly in both themes instead.
class _RewriteContrast extends MinimumTextContrastGuideline {
  const _RewriteContrast();

  @override
  bool shouldSkipNode(SemanticsData data) =>
      data.label == '⌘↵' || super.shouldSkipNode(data);
}

// Sample the composited window so transparent ancestors cannot hide a
// mismatch between the selected theme and the platform background.
Future<void> _expectLabelColors(
  WidgetTester tester,
  String label,
  Color foreground,
  Color background, {
  Type? within,
}) async {
  final words = find.text(label);
  final bounds = tester
      .getRect(
        within == null
            ? words
            : find.descendant(of: find.byType(within), matching: words),
      )
      .inflate(1);
  final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
  final colors = await tester.runAsync(() async {
    final image = await layer.toImage(bounds);
    final data = (await image.toByteData())!;
    image.dispose();
    return {
      for (var i = 0; i < data.lengthInBytes; i += 4)
        Color.fromARGB(
          data.getUint8(i + 3),
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        ),
    };
  });
  expect(colors, containsAll([foreground, background]), reason: label);
  final ink = foreground.computeLuminance() + 0.05;
  final fill = background.computeLuminance() + 0.05;
  expect(
    ink > fill ? ink / fill : fill / ink,
    greaterThanOrEqualTo(4.5),
    reason: label,
  );
}
