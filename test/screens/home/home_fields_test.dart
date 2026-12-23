import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_field.dart';
import 'package:make_it_sound_natural/screens/home/variant_card.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';
import 'home_test_support.dart';

/// What happens to the texts in the two fields of the main screen.
void main() {
  const source = Key('rewrite-source');
  const contextField = Key('rewrite-context');
  late NativeSideStub native;

  setUp(() {
    SharedPreferences.setMockInitialValues(readyPreferences);
    native = NativeSideStub();
    native.answers.addAll({
      MethodChannelMethods.checkAccessibilityPermissions: () => true,
      MethodChannelMethods.getStoredOpenRouterApiKey: () => 'key',
      MethodChannelMethods.generateVariants: () => markedVariants('one'),
    });
  });

  Future<void> pumpHome(WidgetTester tester) async {
    await pumpInApp(tester, const HomeScreen());
    await tester.pumpAndSettle();
    addTearDown(dismissAppToast);
  }

  Future<void> startRun(WidgetTester tester) => pressWith(
    tester,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.enter,
  );

  CorrectionVariantKind? selected(WidgetTester tester) => tester
      .widgetList<VariantCard>(find.byType(VariantCard))
      .where((card) => card.isSelected)
      .firstOrNull
      ?.kind;

  Future<String?> savedContext() async =>
      (await SharedPreferences.getInstance()).getString('user_context');

  for (final field in [source, contextField]) {
    testWidgets('⌥4 is a letter for who writes on in $field', (tester) async {
      await pumpHome(tester);
      await tester.enterText(find.byKey(source), 'one');
      await startRun(tester);
      await tester.pumpAndSettle();
      final before = selected(tester);
      expect(before, isNot(CorrectionVariantKind.concise));

      Future<void> pressOption4() async {
        await pressWith(
          tester,
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.exclamation,
          physicalKey: PhysicalKeyboardKey.digit4,
        );
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byKey(field), 'one and more');
      await tester.pumpAndSettle();
      await pressOption4();
      expect(selected(tester), before);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await pressOption4();
      expect(selected(tester), CorrectionVariantKind.concise);
    });
  }

  testWidgets('the wave of every style moves during a run', (tester) async {
    final answer = Completer<String>();
    native.answers[MethodChannelMethods.generateVariants] = () => answer.future;
    await pumpHome(tester);
    Iterable<bool> moving() => tester
        .widgetList<ToneWave>(
          find.descendant(
            of: find.byType(VariantCard),
            matching: find.byType(ToneWave),
          ),
        )
        .map((wave) => wave.isRunning);
    expect(moving(), [false, false, false, false]);

    await tester.enterText(find.byKey(source), 'one');
    await startRun(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(moving(), [true, true, true, true]);

    answer.complete(markedVariants('one'));
    await tester.pumpAndSettle();
    expect(moving(), [false, false, false, false]);
  });

  testWidgets('the context is saved and sent, also when it is cleared', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(contextField), 'For a client');
    await tester.pumpAndSettle();
    expect(await savedContext(), 'For a client');
    expect(
      native.argumentsOf(MethodChannelMethods.setContext).last,
      'For a client',
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(contextField),
        matching: find.text('Clear'),
      ),
    );
    await tester.pumpAndSettle();
    expect(await savedContext(), anyOf(isNull, isEmpty));
    expect(native.argumentsOf(MethodChannelMethods.setContext).last, '');
  });

  testWidgets('a context that a shortcut takes comes into the field', (
    tester,
  ) async {
    await pumpHome(tester);
    unawaited(
      native.send(MethodChannelMethods.storeContext, {
        'text': 'From a letter',
        'replace': true,
      }),
    );
    await tester.pumpAndSettle();

    final field = tester.widget<RewriteField>(find.byKey(contextField));
    expect(field.controller.text, 'From a letter');
  });
}
