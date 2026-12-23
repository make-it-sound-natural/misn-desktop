import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/auth_failure_panel.dart';
import 'package:make_it_sound_natural/screens/home/results_row.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_workspace.dart';
import 'package:make_it_sound_natural/screens/home/run_button.dart';
import 'package:make_it_sound_natural/screens/home/source_fields.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';

import 'home_test_support.dart';

void main() {
  late TestRewrite test;

  Future<void> pumpWorkspace(
    WidgetTester tester, {
    Size size = const Size(1140, 644),
    bool isMotionReduced = false,
  }) async {
    test = await TestRewrite.create();
    final contextText = TextEditingController();
    addTearDown(contextText.dispose);
    await pumpInApp(
      tester,
      Scaffold(
        body: RewriteWorkspace(
          rewrite: test.controller,
          settings: test.settings,
          source: test.source,
          contextText: contextText,
          onContextChanged: () {},
          onClearContext: contextText.clear,
          onCheckKey: () {},
        ),
      ),
      size: size,
      isMotionReduced: isMotionReduced,
    );
    await tester.pumpAndSettle();
  }

  /// Starts a run that goes on until the test completes the answer.
  Completer<String> startRun(WidgetTester tester, String text) {
    final answer = Completer<String>();
    test.native.generate = (_) => answer.future;
    unawaited(test.run(text));
    return answer;
  }

  double cardsHeight(WidgetTester tester) =>
      tester.getSize(find.byType(ResultsRow)).height;

  final hint = find.textContaining('Select text in any app');

  testWidgets('an empty page explains itself', (tester) async {
    await pumpWorkspace(tester);

    expect(hint, findsOneWidget);
    expect(cardsHeight(tester), lessThan(200));
  });

  testWidgets('the cards grow without a jump when a run starts', (
    tester,
  ) async {
    await pumpWorkspace(tester);
    final low = cardsHeight(tester);
    final answer = startRun(tester, 'one');
    await tester.pump();
    expect(cardsHeight(tester), moreOrLessEquals(low, epsilon: 1));

    var last = cardsHeight(tester);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      final now = cardsHeight(tester);
      expect(now, greaterThanOrEqualTo(last));
      expect(now - last, lessThan(90));
      last = now;
    }
    expect(last, greaterThan(low + 100));
    expect(hint, findsNothing);

    answer.complete(markedVariants('one'));
    await tester.pumpAndSettle();
    expect(find.text('one formal'), findsOneWidget);
    expect(cardsHeight(tester), moreOrLessEquals(last, epsilon: 1));
  });

  testWidgets('everything is in its place at once without motion', (
    tester,
  ) async {
    await pumpWorkspace(tester, isMotionReduced: true);
    final low = cardsHeight(tester);
    final answer = startRun(tester, 'one');
    await tester.pump();
    final open = cardsHeight(tester);
    expect(open, greaterThan(low + 100));

    await tester.pump(const Duration(seconds: 1));
    expect(cardsHeight(tester), open);
    expect(tester.takeException(), isNull);
    answer.complete(markedVariants('one'));
    await tester.pumpAndSettle();
  });

  testWidgets('a stopped first run leaves the page as it was', (tester) async {
    await pumpWorkspace(tester);
    final low = cardsHeight(tester);
    final answer = startRun(tester, 'one');
    await tester.pump(const Duration(seconds: 1));
    test.controller.cancel();
    await tester.pumpAndSettle();

    expect(cardsHeight(tester), moreOrLessEquals(low));
    expect(hint, findsOneWidget);
    answer.complete(markedVariants('one'));
    await tester.pumpAndSettle();
    expect(find.text('one formal'), findsNothing);
  });

  testWidgets('long texts get more room, short ones give it back', (
    tester,
  ) async {
    await pumpWorkspace(tester);
    startRun(tester, 'one').complete(markedVariants('one'));
    await tester.pumpAndSettle();
    final short = cardsHeight(tester);

    final long = 'This is a sentence with a few words. ' * 12;
    startRun(tester, long).complete(markedVariants(long));
    await tester.pumpAndSettle();
    expect(cardsHeight(tester), greaterThan(short + 20));
  });

  testWidgets('a rejected key takes the place of the cards', (tester) async {
    await pumpWorkspace(tester);
    final answer = startRun(tester, 'one');
    await tester.pump();
    await SettingsService().recordProviderAuthFailure(
      provider: 'openrouter',
      message: 'Invalid key',
    );
    answer.completeError(PlatformException(code: 'API_ERROR'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthFailurePanel), findsOneWidget);
    expect(find.byType(ResultsRow), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the cards come back with the next run', (tester) async {
    await pumpWorkspace(tester);
    final answer = startRun(tester, 'one');
    await tester.pump();
    await SettingsService().recordProviderAuthFailure(
      provider: 'openrouter',
      message: 'Invalid key',
    );
    answer.completeError(PlatformException(code: 'API_ERROR'));
    await tester.pumpAndSettle();

    startRun(tester, 'two').complete(markedVariants('two'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthFailurePanel), findsNothing);
    expect(find.text('two balanced'), findsOneWidget);
  });

  testWidgets('the ring lies on the border of fields and cards', (
    tester,
  ) async {
    await pumpWorkspace(tester);
    startRun(tester, 'one').complete(markedVariants('one'));
    await tester.pumpAndSettle();
    final fields = tester.getRect(find.byType(SourceFields));
    final cards = tester.getRect(find.byType(ResultsRow));
    final run = tester.getRect(find.byType(RunButton));

    expect(run.center.dy, greaterThan(fields.bottom - 1));
    expect(run.center.dy, lessThan(cards.top + 1));
    expect(run.top, lessThan(fields.bottom));
    expect(run.bottom, greaterThan(cards.top));
  });

  for (final size in const [Size(800, 600), Size(940, 524), Size(1400, 1000)]) {
    testWidgets('fits into ${size.width} × ${size.height}', (tester) async {
      await pumpWorkspace(tester, size: size);
      expect(tester.takeException(), isNull);

      final long = 'This is a sentence with a few words. ' * 12;
      startRun(tester, long).complete(markedVariants(long));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      test.controller.openCorrections(1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
