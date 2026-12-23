import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/updates_section.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/app_switch.dart';

import 'settings_page_harness.dart';

final Finder _checkButton = find.widgetWithText(FilledButton, 'Check');
final Finder _switch = find.byKey(const Key('automaticUpdateChecks-switch'));

const _serverIsSilent =
    'The update server did not respond. Check your connection.';

const Map<String, Object?> _success = {'success': true, 'error': null};

void main() {
  /// The page for a Mac that has looked for updates at [lastCheck].
  SettingsPageHarness harnessOf(WidgetTester tester, {DateTime? lastCheck}) {
    final page = SettingsPageHarness(tester, SettingsSectionId.updates);
    page.native.answers.addAll({
      'getLastUpdateCheck': () => lastCheck?.toUtc().toIso8601String(),
      'checkForUpdates': () => _success,
    });
    return page;
  }

  AppMarkPose pose(WidgetTester tester) => tester
      .widget<AppStateSign>(
        find.descendant(
          of: find.byType(UpdatesSettingsSection),
          matching: find.byType(AppStateSign),
        ),
      )
      .pose;

  int checksOf(SettingsPageHarness page) =>
      page.native.argumentsOf('checkForUpdates').length;

  testWidgets('shows a check, what it has found, and then nothing of it', (
    tester,
  ) async {
    final page = harnessOf(
      tester,
      lastCheck: DateTime.now().subtract(const Duration(days: 3)),
    );
    final answer = Completer<Object?>();
    page.native.answers['checkForUpdates'] = () => answer.future;
    await page.pump();
    expect(find.text('Last checked: 3 days ago'), findsOneWidget);
    expect(pose(tester), AppMarkPose.rest);

    await tester.tap(_checkButton);
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    expect(find.text('Last checked: 3 days ago'), findsOneWidget);
    expect(pose(tester), AppMarkPose.running);
    expect(tester.widget<FilledButton>(_checkButton).onPressed, isNull);

    answer.complete(_success);
    await tester.pump();
    expect(find.text('Up to date'), findsOneWidget);
    expect(find.text('Last checked: Just now'), findsOneWidget);
    expect(pose(tester), AppMarkPose.success);
    expect(tester.widget<FilledButton>(_checkButton).onPressed, isNotNull);

    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text('Up to date'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(find.text('Last checked: Just now'), findsOneWidget);
    expect(pose(tester), AppMarkPose.rest);
  });

  testWidgets('a double click checks once', (tester) async {
    final page = harnessOf(tester);
    final answer = Completer<Object?>();
    page.native.answers['checkForUpdates'] = () => answer.future;
    await page.pump();

    await tester.tap(_checkButton);
    await tester.tap(_checkButton);
    await tester.pump();
    expect(checksOf(page), 1);

    answer.complete(_success);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('another check during the message starts its time anew', (
    tester,
  ) async {
    final page = harnessOf(tester);
    await page.pump();
    await tester.tap(_checkButton);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(_checkButton);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(checksOf(page), 2);
    expect(find.text('Up to date'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Check for Updates'), findsOneWidget);
  });

  group('a failed check', () {
    Future<void> check(WidgetTester tester, Object? Function() answer) async {
      final page = harnessOf(tester);
      page.native.answers['checkForUpdates'] = answer;
      await page.pump();
      await tester.tap(_checkButton);
      await tester.pump();
      expect(find.text('Check failed'), findsOneWidget);
      expect(pose(tester), AppMarkPose.error);
    }

    testWidgets('says why, in the words of the updater', (tester) async {
      await check(
        tester,
        () => {'success': false, 'error': 'The feed is broken.\n'},
      );

      expect(find.text('The feed is broken.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('The feed is broken.'), findsNothing);
      expect(find.text('Last checked: Never'), findsOneWidget);
      expect(pose(tester), AppMarkPose.rest);
    });

    for (final (name, answer) in <(String, Object? Function())>[
      ('an empty reason', () => {'success': false, 'error': ' '}),
      ('a reason that is missing', () => {'success': false, 'error': null}),
      ('no answer', () => null),
      ('an error', () => throw PlatformException(code: 'E')),
    ]) {
      testWidgets('with $name says so in the language of the app', (
        tester,
      ) async {
        await check(tester, answer);

        expect(find.text(_serverIsSilent), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(find.text(_serverIsSilent), findsNothing);
      });
    }

    testWidgets('moves nothing when the server is silent', (tester) async {
      final page = harnessOf(tester);
      page.native.answers['checkForUpdates'] = () => null;
      for (final size in [14.0, 17.0, 20.0]) {
        await page.pump(window: const Size(980, 600), menuFontSize: size);
        final place = tester.getRect(_switch);

        await tester.tap(_checkButton);
        await tester.pump();

        expect(find.text(_serverIsSilent), findsOneWidget);
        expect(tester.getRect(_switch), place, reason: 'at $size');
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  for (final (outcome, isSuccess, lastCheck) in [
    ('found', true, 'Just now'),
    ('stopped', false, 'Never'),
  ]) {
    testWidgets('says nothing when the window of the updater has said that '
        'the check is $outcome', (tester) async {
      final page = harnessOf(tester);
      final answer = Completer<Object?>();
      page.native.answers['checkForUpdates'] = () => answer.future;
      await page.pump();
      await tester.tap(_checkButton);
      await tester.pump();
      expect(pose(tester), AppMarkPose.running);

      answer.complete({
        'outcome': outcome,
        'success': isSuccess,
        'error': null,
      });
      await tester.pumpAndSettle();

      expect(find.text('Check for Updates'), findsOneWidget);
      expect(find.text('Last checked: $lastCheck'), findsOneWidget);
      expect(pose(tester), AppMarkPose.rest);
    });
  }

  testWidgets('shows when the updater has looked for the update that its '
      'window shows again', (tester) async {
    final page = harnessOf(tester);
    await page.pump();
    expect(find.text('Last checked: Never'), findsOneWidget);

    // It has looked by itself since the page is open.
    final lastCheck = DateTime.now().subtract(const Duration(hours: 1));
    page.native.answers.addAll({
      'getLastUpdateCheck': lastCheck.toUtc().toIso8601String,
      'checkForUpdates': () => {'outcome': 'stopped', 'success': false},
    });
    await tester.tap(_checkButton);
    await tester.pumpAndSettle();

    expect(find.text('Last checked: 1 hour ago'), findsOneWidget);
  });

  testWidgets('a check that nobody answers ends by itself', (tester) async {
    final page = harnessOf(tester);
    final answer = Completer<Object?>();
    page.native.answers['checkForUpdates'] = () => answer.future;
    await page.pump();
    await tester.tap(_checkButton);

    await tester.pump(const Duration(seconds: 69));
    expect(find.text('Checking…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(tester.widget<FilledButton>(_checkButton).onPressed, isNotNull);

    // A very late answer still counts.
    answer.complete(_success);
    await tester.pump();
    expect(find.text('Up to date'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Check for Updates'), findsOneWidget);
  });

  for (final (name, late) in [
    // What the updater answers as soon as a new check begins.
    ('stopped', {'outcome': 'stopped', 'success': false, 'error': null}),
    ('up to date', _success),
    ('failed', {'success': false, 'error': 'The feed is broken.'}),
  ]) {
    testWidgets('the late answer "$name" of an older check changes nothing', (
      tester,
    ) async {
      final page = harnessOf(tester);
      final answers = [Completer<Object?>(), Completer<Object?>()];
      page.native.answers['checkForUpdates'] = () =>
          answers[checksOf(page) - 1].future;
      await page.pump();
      await tester.tap(_checkButton);
      await tester.pump(const Duration(seconds: 70));
      await tester.tap(_checkButton);
      await tester.pump();
      expect(checksOf(page), 2);

      answers.first.complete(late);
      await tester.pump();
      expect(find.text('Checking…'), findsOneWidget);
      expect(find.text('Last checked: Never'), findsOneWidget);
      expect(pose(tester), AppMarkPose.running);

      answers.last.complete(_success);
      await tester.pump();
      expect(find.text('Up to date'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });
  }

  for (final method in ['getAutomaticUpdateChecks', 'getLastUpdateCheck']) {
    testWidgets(
      'can be left before the answer to $method',
      (tester) => harnessOf(tester).leaveBeforeAnswerTo(method),
    );
  }

  testWidgets('leaves nothing behind when the page goes away', (tester) async {
    final page = harnessOf(tester);
    final answer = Completer<Object?>();
    page.native.answers['checkForUpdates'] = () => answer.future;
    await page.pump();
    await tester.tap(_checkButton);
    await tester.pump();

    await page.leave();
    answer.complete(_success);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Nor while it shows what the check has found.
    page.native.answers['checkForUpdates'] = () => _success;
    await page.pump();
    await tester.tap(_checkButton);
    await tester.pump();
    expect(find.text('Up to date'), findsOneWidget);
    await page.leave();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  group('the time of the last check', () {
    for (final (past, words) in [
      (const Duration(seconds: 30), 'Just now'),
      (const Duration(minutes: 1), '1 minute ago'),
      (const Duration(minutes: 59), '59 minutes ago'),
      (const Duration(hours: 1), '1 hour ago'),
      (const Duration(hours: 23), '23 hours ago'),
      (const Duration(days: 1), '1 day ago'),
      (const Duration(days: 40), '40 days ago'),
      // The clock of the Mac was set back.
      (const Duration(hours: -2), 'Just now'),
    ]) {
      testWidgets('is said as "$words"', (tester) async {
        await harnessOf(
          tester,
          lastCheck: DateTime.now().subtract(past),
        ).pump();

        expect(find.text('Last checked: $words'), findsOneWidget);
      });
    }

    testWidgets('is read anew when the page opens and the app comes back', (
      tester,
    ) async {
      final page = harnessOf(tester);
      var lastCheck = DateTime.now().subtract(const Duration(days: 2));
      page.native.answers['getLastUpdateCheck'] = () =>
          lastCheck.toIso8601String();
      page.section.value = SettingsSectionId.about;
      await page.pump();

      // The app has looked by itself in the meantime.
      lastCheck = DateTime.now().subtract(const Duration(hours: 5));
      page.section.value = SettingsSectionId.updates;
      await tester.pumpAndSettle();
      expect(find.text('Last checked: 5 hours ago'), findsOneWidget);

      lastCheck = DateTime.now();
      await page.comeBack();
      expect(find.text('Last checked: Just now'), findsOneWidget);
    });

    testWidgets('never goes back', (tester) async {
      final page = harnessOf(
        tester,
        lastCheck: DateTime.now().subtract(const Duration(days: 9)),
      );
      await page.pump();
      await tester.tap(_checkButton);
      await tester.pump();
      expect(find.text('Last checked: Just now'), findsOneWidget);

      await page.comeBack();
      await tester.pump(const Duration(seconds: 3));

      expect(find.text('Last checked: Just now'), findsOneWidget);
    });

    testWidgets('may come after the page is gone', (tester) async {
      final page = harnessOf(tester);
      await page.pump();
      final answer = Completer<Object?>();
      page.native.answers['getLastUpdateCheck'] = () => answer.future;
      await page.comeBack();

      await page.leave();
      answer.complete(null);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('leaves its line empty until it is known', (tester) async {
      final page = harnessOf(tester);
      final isAutomatic = Completer<Object?>();
      page.native.answers['getAutomaticUpdateChecks'] = () =>
          isAutomatic.future;
      await page.pump();
      final button = tester.getRect(_checkButton);
      expect(find.textContaining('Last checked'), findsNothing);
      expect(_switch, findsNothing);

      isAutomatic.complete(false);
      await tester.pumpAndSettle();

      expect(find.text('Last checked: Never'), findsOneWidget);
      expect(tester.widget<AppSwitch>(_switch).value, isFalse);
      expect(tester.getRect(_checkButton), button);
    });
  });

  testWidgets(
    'the button keeps the keyboard during a check',
    (tester) async {
      final page = harnessOf(tester);
      final answers = <Completer<Object?>>[];
      page.native.answers['checkForUpdates'] = () {
        answers.add(Completer<Object?>());
        return answers.last.future;
      };
      await page.pump();
      await page.tabTo(_checkButton);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Checking…'), findsOneWidget);
      expect(page.hasFocus(_checkButton), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 200));
      expect(answers, hasLength(1));

      answers.single.complete(_success);
      await tester.pump();
      expect(page.hasFocus(_checkButton), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(answers, hasLength(2));
      answers.last.complete(_success);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('Space turns the automatic checks off', (tester) async {
    final page = harnessOf(tester);
    await page.pump();
    await page.tabTo(_switch);

    await page.type(LogicalKeyboardKey.space);

    expect(page.native.argumentsOf('setAutomaticUpdateChecks'), [false]);
    expect(tester.widget<AppSwitch>(_switch).value, isFalse);
    expect(page.hasFocus(_switch), isTrue);
  });

  testWidgets('screen readers follow the check and know the switch', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final page = harnessOf(tester);
    await page.pump();

    expect(
      tester.getSemantics(find.text('Check for Updates')),
      matchesSemantics(
        label: 'Check for Updates\nLast checked: Never',
        isLiveRegion: true,
      ),
    );
    expect(
      tester.getSemantics(_switch),
      matchesSemantics(
        label: 'Automatic checks',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('asks for no movement when macOS wants less of it', (
    tester,
  ) async {
    final page = harnessOf(tester);
    await page.pump(reducesMotion: true);

    await tester.tap(_checkButton);
    await tester.pump();
    await tester.pump();

    expect(find.text('Up to date'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (window, menuFontSize) in [
      (const Size(980, 600), 20.0),
      (const Size(800, 600), 14.0),
    ]) {
      testWidgets('a long reason fits into $window in $locale', (tester) async {
        final page = harnessOf(tester);
        final reason = 'The server of the updates has no certificate. ' * 6;
        page.native.answers['checkForUpdates'] = () => {
          'success': false,
          'error': reason,
        };
        await page.pump(
          window: window,
          locale: locale,
          menuFontSize: menuFontSize,
        );

        await tester.tap(find.byType(FilledButton));
        await tester.pump();

        expect(find.text(reason.trim()), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }
}
