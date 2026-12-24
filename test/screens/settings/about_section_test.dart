import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/about_section.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

import 'settings_page_harness.dart';

const _links = MethodChannel('plugins.flutter.io/url_launcher');

final Finder _whatsNew = find.byKey(const Key('about-whatsNew'));
final Finder _build = find.byKey(const Key('about-build'));
final Finder _copy = find.byKey(const Key('copyAppDiagnostics-button'));

void main() {
  late List<String> opened;
  late Object? Function() answerOfMacOS;

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    opened = [];
    answerOfMacOS = () => true;
    messenger().setMockMethodCallHandler(_links, (call) async {
      if (call.method != 'launch') return null;
      opened.add((call.arguments as Map<Object?, Object?>)['url']! as String);
      return answerOfMacOS();
    });
  });

  tearDown(() => messenger().setMockMethodCallHandler(_links, null));

  SettingsPageHarness harnessOf(WidgetTester tester) =>
      SettingsPageHarness(tester, SettingsSectionId.about);

  /// The words of the page, without those of its frame.
  Iterable<String?> wordsOf(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(AboutSettingsSection),
          matching: find.bySubtype<Text>(),
        ),
      )
      .map((text) => text.data);

  group('without an answer about the version', () {
    testWidgets('speaks the language of the app', (tester) async {
      final page = harnessOf(tester);
      page.native.answers.remove('getAppVersion');
      await page.pump(locale: const Locale('de'));

      expect(wordsOf(tester), isNot(contains(contains('Unknown'))));
      expect(wordsOf(tester), isNot(contains(startsWith('Version '))));
      expect(find.text('Unbekannt'), findsNWidgets(2));
    });

    testWidgets('still tells the developers', (tester) async {
      final copied = <String>[];
      messenger().setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          final data = call.arguments as Map<Object?, Object?>;
          copied.add(data['text']! as String);
        }
        return null;
      });
      addTearDown(
        () => messenger().setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final page = harnessOf(tester);
      page.native.answers.remove('getAppVersion');
      await page.pump();

      await tester.tap(_copy);
      await tester.pump();

      expect(
        copied.single,
        'Make It Sound Natural\n'
        'Version: Unknown\n'
        'Build: Unknown\n'
        'Channel: Unknown',
      );
    });
  });

  testWidgets('keeps its rows in place while the version is loading', (
    tester,
  ) async {
    final page = harnessOf(tester);
    final version = Completer<Object?>();
    page.native.answers['getAppVersion'] = () => version.future;
    await page.pump();
    final build = tester.getRect(_build);
    final name = tester.getRect(find.text('Make It Sound Natural'));
    expect(wordsOf(tester), isNot(contains(contains('Unknown'))));

    version.complete({'version': '1.2.3', 'build': '45'});
    await tester.pumpAndSettle();

    expect(find.text('Version 1.2.3'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);
    expect(find.text('Stable'), findsOneWidget);
    expect(tester.getRect(_build), build);
    expect(tester.getRect(find.text('Make It Sound Natural')), name);
  });

  testWidgets(
    'can be left before the version is known',
    (tester) => harnessOf(tester).leaveBeforeAnswerTo('getAppVersion'),
  );

  group('a link', () {
    testWidgets('opens its page once after a double click', (tester) async {
      await harnessOf(tester).pump();

      await tester.tap(_whatsNew);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(_whatsNew);
      await tester.pump();
      expect(opened, hasLength(1));

      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(_whatsNew);
      await tester.pump();
      expect(opened, hasLength(2));
    });

    testWidgets('says when macOS can not open its page', (tester) async {
      answerOfMacOS = () => throw PlatformException(code: 'E');
      await harnessOf(tester).pump();

      await tester.tap(_whatsNew);
      await tester.pumpAndSettle();

      expect(find.text("Couldn't open the link"), findsOneWidget);
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.error,
      );
      expect(tester.takeException(), isNull);

      answerOfMacOS = () => true;
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(_whatsNew);
      await tester.pumpAndSettle();
      expect(appToastMessage.value, isNull, reason: 'it is open now');
    });

    testWidgets('says nothing any more when the page is gone', (tester) async {
      final answer = Completer<Object?>();
      answerOfMacOS = () => answer.future;
      final page = harnessOf(tester);
      await page.pump();
      await tester.tap(_whatsNew);
      await tester.pump();

      await page.leave();
      answer.complete(false);
      await tester.pump();

      expect(appToastMessage.value, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('to a new issue tells the developers in English', (
      tester,
    ) async {
      final page = harnessOf(tester);
      page.native.answers['getAppVersion'] = () => {
        'version': '1.2.3',
        'build': '45',
        'releaseChannel': 'nightly',
      };
      await page.pump(locale: const Locale('ru'));
      expect(find.text('Ночной'), findsOneWidget);

      await tester.tap(find.byKey(const Key('about-reportIssue')));
      await tester.pump();

      expect(
        Uri.parse(opened.single).queryParameters['body'],
        'Make It Sound Natural\n'
        'Version: 1.2.3\n'
        'Build: 45\n'
        'Channel: Nightly',
      );
    });

    testWidgets('works with the keyboard', (tester) async {
      final page = harnessOf(tester);
      await page.pump();
      await page.tabTo(find.byKey(const Key('about-license')));

      await page.type(LogicalKeyboardKey.enter);

      expect(opened.single, endsWith('/LICENSE'));
    });
  });

  testWidgets('screen readers say a value with its name, and a link as one', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await harnessOf(tester).pump();

    expect(tester.getSemantics(_build), containsSemantics(label: 'Build\n45'));
    expect(
      tester.getSemantics(_whatsNew),
      containsSemantics(
        label: "What's new\nReleases and release notes on GitHub",
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (window, menuFontSize) in [
      (const Size(980, 600), 20.0),
      (const Size(800, 600), 14.0),
    ]) {
      testWidgets('a long version fits into $window in $locale', (
        tester,
      ) async {
        final page = harnessOf(tester);
        page.native.answers['getAppVersion'] = () => {
          'version': '10.20.30-nightly.20261216.12',
          'build': '20261216012',
          'releaseChannel': 'nightly',
        };
        await page.pump(
          window: window,
          locale: locale,
          menuFontSize: menuFontSize,
        );

        expect(find.text('20261216012'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('about-license')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
