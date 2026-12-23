import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/setup_bar.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home/home_test_support.dart';

/// What VoiceOver finds on the screens of the app, one thing after the other.
void main() {
  Future<FakeNative> pumpHome(
    WidgetTester tester, {
    Map<String, Object> preferences = const {},
  }) async {
    SharedPreferences.setMockInitialValues({
      ...readyPreferences,
      ...preferences,
    });
    final native = FakeNative();
    addTearDown(dismissAppToast);
    await pumpInApp(tester, const HomeScreen());
    await tester.pumpAndSettle();
    return native;
  }

  Future<void> rewrite(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('rewrite-source')), text);
    await tester.pump();
    await tester.tap(find.byKey(const Key('rewrite-process')));
    await tester.pumpAndSettle();
  }

  Iterable<SemanticsData> everything(WidgetTester tester) => tester.semantics
      .simulatedAccessibilityTraversal()
      .map((node) => node.getSemanticsData());

  /// What can be pressed but has no name. macOS is not told the tooltip, which
  /// is here only to find the button.
  List<String> nameless(WidgetTester tester) => [
    for (final it in everything(tester))
      if (it.hasAction(SemanticsAction.tap) &&
          !it.flagsCollection.isTextField &&
          it.label.isEmpty)
        'tooltip "${it.tooltip}", value "${it.value}", at ${it.rect}',
  ];

  testWidgets('every button beside the setup bar has a name', (tester) async {
    await pumpHome(tester, preferences: {'openai_model': ''});

    expect(find.byType(SetupBar), findsOneWidget);
    expect(nameless(tester), isEmpty);
  });

  testWidgets('every button of the main screen has a name', (tester) async {
    final native = await pumpHome(tester);
    await rewrite(tester, 'one');
    expect(nameless(tester), isEmpty, reason: 'with four variants');

    await tester.tap(find.text('1 edit').first);
    await tester.pumpAndSettle();
    expect(nameless(tester), isEmpty, reason: 'with one open variant');

    native.generate = (_) => throw Exception('No connection');
    await rewrite(tester, 'two');
    expect(find.byType(AppToast), findsOneWidget);
    expect(nameless(tester), isEmpty, reason: 'with a message');
  });

  testWidgets('the variants are read one after the other', (tester) async {
    await pumpHome(tester);
    await rewrite(tester, 'one');

    final labels = everything(tester).map((it) => it.label).toList();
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
      for (final it in everything(tester))
        if (it.flagsCollection.isTextField) 'field' else it.label,
    ];
    final start = found.indexOf('Clear') - 1;
    expect(
      found.sublist(start, start + 3),
      ['Text to improve', 'Clear', 'field'],
    );
  });
}
