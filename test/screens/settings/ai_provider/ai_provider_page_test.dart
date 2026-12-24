import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

import 'provider_test_support.dart';

void main() {
  late ProviderWorld world;

  setUp(() {
    usePreferences();
    world = ProviderWorld();
  });

  AppPopupSelect<String> picker(WidgetTester tester) =>
      tester.widget(part('modelPicker'));

  Future<void> choose(WidgetTester tester, String model) async {
    await press(tester, 'modelPicker');
    await tester.tap(find.text(model).last);
    await tester.pumpAndSettle();
  }

  group('a note', () {
    testWidgets('opens smoothly when the new model needs a key', (
      tester,
    ) async {
      world.native.answers[MethodChannelMethods.getStoredApiKey] = () => '';
      await world.open(tester);
      expect(find.byType(AppNote), findsNothing);

      await press(tester, 'modelPicker');
      await tester.tap(find.text('gpt-6-luna').last);
      final heights = <double>{};
      while (tester.binding.hasScheduledFrame) {
        await tester.pump(const Duration(milliseconds: 16));
        heights.add(tester.getTopLeft(part('reasoningPicker')).dy);
      }

      expect(heights.length, greaterThan(4));
      expect(find.text('API key required for corrections'), findsOneWidget);
      final note = find.widgetWithText(AppNote, 'OpenAI');
      await tester.tap(
        find.descendant(of: note, matching: find.byType(FilledButton)),
      );
      await tester.pumpAndSettle();
      expect(part('keyDialogField'), findsOneWidget);
    });

    testWidgets('of a refused key is gone when the key is changed', (
      tester,
    ) async {
      usePreferences(
        more: {
          'provider_auth_failure_$gateway': refusalOf(
            gateway,
            message: 'Token expired.',
          ),
        },
      );
      await world.open(tester);
      expect(find.text('Gateway rejected your API key.'), findsOneWidget);
      expect(find.textContaining('Token expired'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AppNote),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(part('keyDialogField'), 'new-key');
      await tester.tap(part('saveKey'));
      await tester.pumpAndSettle();

      expect(find.byType(AppNote), findsNothing);
      expect(find.text('API key saved'), findsOneWidget);
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
    });

    testWidgets('says that all models are hidden', (tester) async {
      usePreferences(
        more: {
          'llm_hidden_models': [
            for (final slug in [
              'gpt-6-luna',
              'gpt-6.1-terra',
              'gpt-6.1-sol',
              'gpt-6-astra',
            ])
              '$openAi::$slug',
            for (final slug in [
              'claude-haiku-5-5',
              'claude-sonnet-5-5',
              'claude-opus-5-5',
            ])
              '$anthropic::$slug',
          ],
        },
      );
      await world.open(tester);
      expect(find.text('All models are hidden'), findsNothing);

      await press(tester, 'visibility-$gateway-$llama');
      expect(find.text('All models are hidden'), findsOneWidget);
      expect(picker(tester).enabled, isFalse);
      expect(part('reasoningPicker'), findsNothing);

      await press(tester, 'visibility-$gateway-$llama');
      expect(find.text('All models are hidden'), findsNothing);
      expect(picker(tester).enabled, isTrue);
    });
  });

  group('the list', () {
    testWidgets('does not move below the pointer', (tester) async {
      await world.open(tester);
      final eye = part('visibility-$gateway-$llama');
      await tester.ensureVisible(eye);
      await tester.pumpAndSettle();
      final before = tester.getCenter(eye);

      // The rows at the top of the page fold away, for no model is selected
      // any more.
      await tester.tapAt(before);
      final places = <Offset>{};
      while (tester.binding.hasScheduledFrame) {
        await tester.pump(const Duration(milliseconds: 16));
        places.add(tester.getCenter(eye));
      }

      expect(part('reasoningPicker'), findsNothing);
      expect(places, {before});
    });

    testWidgets('changes where a model comes from without a jump', (
      tester,
    ) async {
      await world.open(tester);
      final refresh = part('refreshModels');
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      final row = find.textContaining('gpt-6-luna', findRichText: true);
      final before = tester.getTopLeft(row);
      world.respond = (_) async => modelList(['gpt-6-luna', 'gpt-6.1-sol']);

      await tester.tap(refresh);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('from provider', findRichText: true),
        findsAny,
      );
      expect(tester.getTopLeft(row), before);
    });
  });

  testWidgets('a provider has its name as a heading and a button for its key', (
    tester,
  ) async {
    await world.open(tester);
    Finder wordsOn(String button, String words) =>
        find.descendant(of: part(button), matching: find.text(words));

    expect(wordsOn('keyButton-$openRouter', 'Set API key'), findsOneWidget);
    expect(wordsOn('keyButton-$openAi', 'Change API key'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Gateway')),
      containsSemantics(label: 'Gateway', isHeader: true),
    );
  });

  testWidgets('a provider has the same distances as the rows below it', (
    tester,
  ) async {
    await world.open(tester);
    double between(String pen, String bin) =>
        tester.getTopLeft(part(bin)).dx - tester.getTopRight(part(pen)).dx;
    expect(
      between('editProvider-$gateway', 'deleteProvider-$gateway'),
      between('editModel-$gateway-$llama', 'deleteModel-$gateway-$llama'),
    );

    final name = tester.getRect(find.text('Gateway'));
    final note = tester.getRect(find.textContaining('API key set').last);
    expect(note.top - name.bottom, 2, reason: 'like the title of a setting');
  });

  testWidgets('only the wide button of a provider goes below its name', (
    tester,
  ) async {
    await world.open(
      tester,
      window: const Size(980, 600),
      menuFontSize: 20,
      locale: const Locale('de'),
    );

    final name = tester.getRect(find.text('Gateway'));
    final key = tester.getRect(part('keyButton-$gateway'));
    expect(key.top, greaterThan(name.bottom));
    expect(key.left, name.left);
    for (final (sign, below) in [
      ('editProvider-$gateway', 'deleteModel-$gateway-$llama'),
      ('deleteProvider-$gateway', 'visibility-$gateway-$llama'),
    ]) {
      expect(tester.getRect(part(sign)).bottom, lessThan(key.top));
      expect(
        tester.getCenter(part(sign)).dx,
        moreOrLessEquals(tester.getCenter(part(below)).dx, epsilon: 0.01),
        reason: 'in one column with the signs of the models',
      );
    }
  });

  testWidgets('says that the models are refreshed', (tester) async {
    await world.open(tester);
    world.respond = (_) async => modelList(['gpt-6.2-sol', 'claude-opus-5-5']);
    await press(tester, 'refreshModels');

    expect(find.text('Models refreshed'), findsOneWidget);
  });

  testWidgets('a failed refresh is news for a few seconds', (tester) async {
    await world.open(tester);
    world.respond = (_) async => http.Response('', 500);
    await tester.ensureVisible(part('refreshModels'));
    await tester.tap(part('refreshModels'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not refresh'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not refresh'), findsNothing);
  });

  group('a late answer', () {
    /// Opens another section and lets everything come to its end.
    Future<void> leave(WidgetTester tester) async {
      await tester.tap(find.text('Language'));
      await tester.pumpAndSettle();
    }

    testWidgets('of a refresh says nothing on another page', (tester) async {
      await world.open(tester);
      final answer = Completer<http.Response>();
      world.respond = (_) => answer.future;
      await tester.ensureVisible(part('refreshModels'));
      await tester.tap(part('refreshModels'));
      await tester.pump(const Duration(milliseconds: 100));

      await leave(tester);
      answer.complete(modelList(['gpt-6.2-sol']));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Models refreshed'), findsNothing);
      expect(find.textContaining('Could not refresh'), findsNothing);
    });

    testWidgets('does not stop the refresh for a new key', (tester) async {
      await world.open(tester);
      await press(tester, 'keyButton-$openAi');
      await tester.enterText(part('keyDialogField'), 'new-key');
      final asked = <String?>[];
      final answer = Completer<http.Response>();
      world.respond = (request) {
        asked.add(request.headers['authorization']);
        return answer.future;
      };
      world.native.answers[MethodChannelMethods.getStoredApiKey] = () =>
          'new-key';
      await tester.tap(part('saveKey'));
      await tester.pump(const Duration(milliseconds: 300));

      await leave(tester);
      answer.complete(modelList(['gpt-6.2-sol']));
      await tester.pumpAndSettle();

      expect(asked, ['Bearer new-key']);
      expect(find.text('API key saved'), findsNothing);
      expect(
        await saved('model_catalog_v1_$openAi'),
        contains('gpt-6.2-sol'),
      );
    });
  });

  testWidgets(
    'can be used with the keyboard alone',
    (tester) async {
      await world.open(tester);

      await tabTo(tester, part('modelPicker'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(await saved('api_provider'), openAi);

      await tabTo(tester, part('reasoningPicker'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(await saved('reasoning_effort'), 'medium');

      await tabTo(tester, part('speedPicker'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(await saved('request_speed'), 'fast');

      await tabTo(tester, part('visibility-$gateway-$llama'));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(await saved('llm_hidden_models'), ['$gateway::$llama']);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        await saved('llm_hidden_models'),
        isEmpty,
        reason: 'the button has kept the focus',
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('has room for all words in every window', (tester) async {
    usePreferences(
      name: 'Gateway of the platform team for the models in our data centre',
      slug: 'accounts/platform-team/models/llama-4-maverick-instruct-turbo',
      model: 'accounts/platform-team/models/llama-4-maverick-instruct-turbo',
      more: {
        'provider_auth_failure_$gateway': refusalOf(
          gateway,
          message: 'The token of this team has expired. Ask for another one.',
        ),
      },
    );
    for (final (window, fontSize) in [
      (const Size(800, 600), 14.0),
      (const Size(980, 600), 20.0),
    ]) {
      for (final locale in AppLocalizations.supportedLocales) {
        await world.open(
          tester,
          window: window,
          menuFontSize: fontSize,
          locale: locale,
        );
        await choose(tester, 'claude-haiku-5-5');

        expect(
          tester.takeException(),
          isNull,
          reason: '$locale in a window of $window',
        );
      }
    }
  });

  testWidgets('does without motion when macOS asks for it', (tester) async {
    await world.open(tester, reducesMotion: true);
    final eye = part('visibility-$gateway-$llama');
    await tester.ensureVisible(eye);
    await tester.pumpAndSettle();
    final before = tester.getCenter(eye);

    await tester.tap(eye);
    await tester.pumpAndSettle(const Duration(milliseconds: 1));

    expect(part('reasoningPicker'), findsNothing);
    expect(tester.getCenter(eye), before);
  });
}
