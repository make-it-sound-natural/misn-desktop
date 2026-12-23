import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/auth_failure_panel.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';

import 'home_test_support.dart';

void main() {
  late List<double> heights;
  late List<String> pressed;

  Future<void> pumpPanel(
    WidgetTester tester, {
    double width = 1140,
    double height = 300,
    double menuFontSize = 14,
    String message = 'Incorrect API key provided',
    Locale? locale,
  }) async {
    heights = [];
    pressed = [];
    await pumpInApp(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: height,
            child: AuthFailurePanel(
              providerName: 'OpenAI',
              message: message,
              onCheckKey: () => pressed.add('check'),
              onRetry: () => pressed.add('retry'),
              onHeight: heights.add,
            ),
          ),
        ),
      ),
      menuFontSize: menuFontSize,
      locale: locale,
    );
    await tester.pump();
  }

  testWidgets('says who has rejected the key, and in which words', (
    tester,
  ) async {
    await pumpPanel(tester);

    expect(find.text('The provider rejected your API key.'), findsOneWidget);
    expect(find.textContaining('Check the key for OpenAI'), findsOneWidget);
    expect(find.text('OpenAI: Incorrect API key provided'), findsOneWidget);
  });

  testWidgets('its sentences do not end with one short word', (tester) async {
    await pumpPanel(tester);

    expect(
      tester
          .widgetList<AppParagraph>(find.byType(AppParagraph))
          .map((words) => words.data),
      [
        'The provider rejected your API key.',
        startsWith('Check the key for OpenAI'),
      ],
    );
  });

  testWidgets('lets the words of the provider run in their own direction', (
    tester,
  ) async {
    await pumpPanel(tester, locale: const Locale('ar'));

    final words = tester.widget<Text>(find.textContaining('Incorrect API key'));
    expect(words.textDirection, TextDirection.ltr);
  });

  testWidgets('leaves out the words of a provider that says nothing', (
    tester,
  ) async {
    await pumpPanel(tester, message: '');

    expect(find.textContaining('OpenAI:'), findsNothing);
  });

  testWidgets('offers to check the key and to run once more', (tester) async {
    await pumpPanel(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Check API key'));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));

    expect(pressed, ['check', 'retry']);
  });

  testWidgets('tells its own height once, not that of its place', (
    tester,
  ) async {
    await pumpPanel(tester);
    await tester.pump(const Duration(seconds: 1));
    final [wide] = heights;
    expect(wide, inInclusiveRange(120, 160));

    // The buttons go below the words, so it gets higher.
    await pumpPanel(tester, width: 560);
    final [narrow] = heights;
    expect(narrow, moreOrLessEquals(wide + 14 + 36, epsilon: 2));
  });

  testWidgets('can be scrolled while its place is still too low', (
    tester,
  ) async {
    await pumpPanel(tester, height: 60);

    expect(tester.takeException(), isNull);
    expect(heights.single, greaterThan(100));
  });

  testWidgets('is read out when it comes', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPanel(tester);

    expect(
      tester.getSemantics(find.byType(AuthFailurePanel)),
      containsSemantics(isLiveRegion: true),
    );
    handle.dispose();
  });
}
