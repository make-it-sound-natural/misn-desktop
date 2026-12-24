import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/home/setup_bar.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home/home_test_support.dart';
import 'spoken_screen.dart';

/// What VoiceOver finds on the screens of the app, one thing after the other.
void main() {
  Future<FakeNative> pumpHome(
    WidgetTester tester, {
    Map<String, Object> preferences = const {},
    String language = 'en',
  }) async {
    SharedPreferences.setMockInitialValues({
      ...readyPreferences,
      ...preferences,
    });
    final native = FakeNative();
    addTearDown(dismissAppToast);
    await pumpInApp(tester, const HomeScreen(), locale: Locale(language));
    await tester.pumpAndSettle();
    return native;
  }

  Future<void> rewrite(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('rewrite-source')), text);
    await tester.pump();
    await tester.tap(find.byKey(const Key('rewrite-process')));
    await tester.pumpAndSettle();
  }

  testWidgets('every button beside the setup bar has a name', (tester) async {
    await pumpHome(tester, preferences: {'openai_model': ''});

    expect(find.byType(SetupBar), findsOneWidget);
    expect(namelessOn(tester), isEmpty);
  });

  testWidgets('every button of the main screen has a name', (tester) async {
    final native = await pumpHome(tester);
    await rewrite(tester, 'one');
    expect(namelessOn(tester), isEmpty, reason: 'with four variants');

    await tester.tap(find.text('1 edit').first);
    await tester.pumpAndSettle();
    expect(namelessOn(tester), isEmpty, reason: 'with one open variant');

    native.generate = (_) => throw Exception('No connection');
    await rewrite(tester, 'two');
    expect(find.byType(AppToast), findsOneWidget);
    expect(namelessOn(tester), isEmpty, reason: 'with a message');
  });

  testWidgets('the fields are read before the button below them', (
    tester,
  ) async {
    await pumpHome(tester);

    final labels = spokenOn(tester).map((it) => it.label).toList();
    expect(
      labels,
      containsAllInOrder([
        'Settings',
        'Text to improve',
        'Resize fields',
        'Context (optional)',
        startsWith('Select text and press'),
        'Process',
        startsWith('Select text in any app'),
        'Balanced',
      ]),
    );
  });

  for (final language in ['en', 'ar']) {
    testWidgets('the button is read between the fields and the variants: '
        '$language', (tester) async {
      await pumpHome(tester, language: language);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(HomeScreen)),
      )!;
      Matcher inOrder(List<String> names) => containsAllInOrder(names);
      List<String> spoken() => [
        for (final it in spokenOn(tester)) it.label,
      ];
      final parts = [
        l10n.textToImprove,
        l10n.resizeFields,
        l10n.contextOptional,
        l10n.process,
      ];

      expect(spoken(), inOrder(parts));
      await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
      await tester.pumpAndSettle();
      expect(spoken(), inOrder(parts));
      await rewrite(tester, 'one');
      expect(spoken(), inOrder([...parts, l10n.balanced, l10n.concise]));
    });
  }

  testWidgets('the variants are read one after the other', (tester) async {
    await pumpHome(tester);
    await rewrite(tester, 'one');

    final labels = spokenOn(tester).map((it) => it.label).toList();
    final names = ['Balanced', 'Casual', 'Formal', 'Concise'];
    final starts = [for (final name in names) labels.indexOf(name)];
    expect(starts, everyElement(isNonNegative));
    for (final (index, name) in names.indexed) {
      final end = index == 3 ? labels.length : starts[index + 1];
      final card = labels.sublist(starts[index], end);
      expect(
        card,
        containsAllInOrder(['one ${name.toLowerCase()}', 'Apply', 'Copy']),
        reason: '$labels',
      );
    }
  });

  testWidgets('a field is read together with its name', (tester) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
    await tester.pumpAndSettle();

    final found = [
      for (final it in spokenOn(tester))
        if (it.flagsCollection.isTextField) 'field' else it.label,
    ];
    final start = found.indexOf('Clear') - 1;
    expect(
      found.sublist(start, start + 3),
      ['Text to improve', 'Clear', 'field'],
    );
  });
}
