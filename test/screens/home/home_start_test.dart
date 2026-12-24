import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/results_row.dart';
import 'package:make_it_sound_natural/screens/home/run_button.dart';
import 'package:make_it_sound_natural/screens/home/setup_bar.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/widgets/app_tone_select.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_support.dart';

void main() {
  /// Where everything stands on the main screen, and what the header shows.
  List<Object> pictureOf(WidgetTester tester) => [
    for (final part in [
      find.byType(RunButton),
      find.byType(ResultsRow),
      find.byKey(const Key('rewrite-source')),
      find.byKey(const Key('rewrite-context')),
    ])
      tester.getRect(part),
    tester.widget<AppToneSelect>(find.byType(AppToneSelect)).value,
  ];

  /// Starts the app and waits until the user sees something.
  Future<Duration> start(WidgetTester tester) async {
    tester.binding.resetFirstFrameSent();
    await pumpInApp(tester, const HomeScreen());
    var waited = Duration.zero;
    const step = Duration(milliseconds: 10);
    while (!tester.binding.sendFramesToEngine) {
      await tester.pump(step);
      waited += step;
    }
    await tester.pump();
    return waited;
  }

  testWidgets('the first picture is the page as the user has left it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      ...readyPreferences,
      // Nothing can be rewritten, so the bar that says so is there.
      'openai_model': '',
    });
    final saved = SettingsService();
    await saved.setDefaultVariant(CorrectionVariantKind.formal);
    await saved.setSourceFieldShare(0.4);
    FakeNative();

    expect(await start(tester), lessThan(const Duration(milliseconds: 100)));

    final first = pictureOf(tester);
    expect(first.last, CorrectionVariantKind.formal);
    expect(find.byType(SetupBar), findsOneWidget);
    await tester.pumpAndSettle();
    expect(pictureOf(tester), first);
  });

  testWidgets('the window comes although macOS asks for the keychain', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(readyPreferences);
    final key = Completer<String?>();
    final native = FakeNative();
    native.answers[MethodChannelMethods.getStoredOpenRouterApiKey] = key.future;

    final waited = await start(tester);
    expect(waited, greaterThan(const Duration(milliseconds: 300)));
    expect(waited, lessThan(const Duration(seconds: 1)));
    expect(find.byType(SetupBar), findsNothing);

    key.complete('key');
    await tester.pumpAndSettle();
    expect(find.byType(SetupBar), findsNothing);
  });

  testWidgets('results that came behind the settings do not move in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(readyPreferences);
    final native = FakeNative();
    await pumpInApp(tester, const HomeScreen());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await native.report(MethodChannelMethods.onTextCaptured, 'one');
    await native.report(
      MethodChannelMethods.onVariantsGenerated,
      markedVariants('one'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settingsNav-rewrite')));
    await tester.pump();
    await tester.pump();

    final first = pictureOf(tester);
    expect(tester.getRect(find.byType(ResultsRow)).height, greaterThan(300));
    await tester.pumpAndSettle();
    expect(pictureOf(tester), first);
  });
}
