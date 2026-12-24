import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_group.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

import 'provider_test_support.dart';

/// The dialogs together with the page that opens them.
void main() {
  const added = 'Provider added — now add its models';
  final dialog = find.byType(AppDialogShell);
  late ProviderWorld world;

  setUp(() {
    usePreferences();
    world = ProviderWorld();
  });

  Future<void> fillProvider(
    WidgetTester tester, {
    String name = 'Second',
    String key = '',
  }) async {
    await tester.enterText(part('providerNameField'), name);
    await tester.enterText(
      part('providerBaseUrlField'),
      'https://second.example.com/v1',
    );
    await tester.enterText(part('providerKeyField'), key);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
  }

  group('a new provider', () {
    testWidgets('comes into view', (tester) async {
      await world.open(tester, window: const Size(800, 600));
      await press(tester, 'addProvider');
      await fillProvider(tester);

      await tester.tap(part('saveProvider'));
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(find.text(added), findsOneWidget);
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
      final group = find.byType(ProviderGroup).last;
      expect(
        find.descendant(of: group, matching: find.text('Second')),
        findsOneWidget,
      );
      expect(tester.getRect(group).bottom, lessThan(600));
    });

    testWidgets('is saved only once by a double click', (tester) async {
      await world.open(tester);
      await press(tester, 'addProvider');
      await fillProvider(tester);

      await tester.tap(part('saveProvider'));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(part('saveProvider'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(await saved('llm_custom_providers'), hasLength(2));
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('waits for a slow Keychain', (tester) async {
      final answer = Completer<void>();
      world.native.answers[MethodChannelMethods.storeCustomProviderApiKey] =
          () => answer.future;
      await world.open(tester);
      await press(tester, 'addProvider');
      await fillProvider(tester, key: 'secret');

      await tester.tap(part('saveProvider'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(find.text(added), findsNothing);

      answer.complete();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(find.text(added), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('is not there when the Keychain refuses its key', (
      tester,
    ) async {
      world.native.answers[MethodChannelMethods.storeCustomProviderApiKey] =
          () => throw lockedKeychain;
      await world.open(tester);
      await press(tester, 'addProvider');
      await fillProvider(tester, key: 'secret');

      await tester.tap(part('saveProvider'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: part('providerDialogError'),
          matching: find.text('Keychain unavailable'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Second'), findsNothing);
      expect(find.text(added), findsNothing);
      expect(await saved('llm_custom_providers'), hasLength(1));
    });

    testWidgets('gets its first model with its own button', (tester) async {
      await world.open(tester);
      await press(tester, 'addProvider');
      await fillProvider(tester);
      await tester.tap(part('saveProvider'));
      await tester.pumpAndSettle();

      await press(tester, 'addModel-second');
      expect(
        tester
            .widget<AppPopupSelect<String>>(part('modelDialogProvider'))
            .value,
        'second',
      );
      await tester.enterText(part('modelDialogSlug'), 'mistral-5');
      await tester.tap(part('saveModel'));
      await tester.pumpAndSettle();

      expect(find.text('Model added to Second'), findsOneWidget);
      expect(part('editModel-second-mistral-5'), findsOneWidget);
      expect(part('addModel-second'), findsNothing);
      expect(
        await saved('api_provider'),
        gateway,
        reason: 'only the user selects another model',
      );
    });
  });

  testWidgets('a key is removed by saving an empty one', (tester) async {
    await world.open(tester);
    await press(tester, 'keyButton-$gateway');
    await tester.tap(part('saveKey'));
    await tester.pumpAndSettle();

    expect(find.text('API key removed'), findsOneWidget);
    expect(find.text('API key saved'), findsNothing);
  });

  group('deleting', () {
    testWidgets('a provider starts with a question', (tester) async {
      await world.open(tester);

      await press(tester, 'deleteProvider-$gateway');
      expect(
        find.text(
          '“Gateway”, its API key and its models will be removed from this '
          'Mac.',
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(find.text('Gateway'), findsOneWidget);

      await press(tester, 'deleteProvider-$gateway');
      await confirm(tester);
      expect(find.text('Gateway'), findsNothing);
      expect(find.text('Provider deleted'), findsOneWidget);
    });

    testWidgets('a provider needs the Keychain', (tester) async {
      world.native.answers[MethodChannelMethods
          .deleteStoredCustomProviderApiKey] = () =>
          throw lockedKeychain;
      await world.open(tester);

      await press(tester, 'deleteProvider-$gateway');
      await confirm(tester);

      expect(find.text('Keychain unavailable'), findsOneWidget);
      expect(find.text('Gateway'), findsOneWidget);
      expect(part('editModel-$gateway-$llama'), findsOneWidget);

      await tester.pump(const Duration(seconds: 115));
      expect(find.text('Keychain unavailable'), findsOneWidget);
    });

    testWidgets('a provider twice is no problem', (tester) async {
      final answer = Completer<void>();
      await world.open(tester);
      world.native.answers[MethodChannelMethods
          .deleteStoredCustomProviderApiKey] = () =>
          answer.future;

      for (var i = 0; i < 2; i++) {
        await press(tester, 'deleteProvider-$gateway');
        await confirm(tester);
      }
      expect(find.text('Gateway'), findsOneWidget);
      answer.complete();
      await tester.pumpAndSettle();

      expect(find.text('Gateway'), findsNothing);
      expect(find.text('Provider deleted'), findsOneWidget);
    });

    testWidgets('a model twice is no problem', (tester) async {
      final answer = Completer<String>();
      await world.open(tester);
      world.native.answers[MethodChannelMethods.getStoredCustomProviderApiKey] =
          () => answer.future;

      for (var i = 0; i < 2; i++) {
        await press(tester, 'deleteModel-$gateway-$llama');
        await confirm(tester);
      }
      expect(part('deleteModel-$gateway-$llama'), findsOneWidget);
      answer.complete('gateway-key');
      await tester.pumpAndSettle();

      expect(part('deleteModel-$gateway-$llama'), findsNothing);
      expect(find.text('Model deleted'), findsOneWidget);
    });

    for (final (what, button, next) in [
      (
        'the last model of a provider',
        'deleteModel-$gateway-$llama',
        'keyButton-$gateway',
      ),
      (
        'a provider',
        'deleteProvider-$gateway',
        'visibility-$anthropic-claude-opus-5-5',
      ),
    ]) {
      testWidgets(
        '$what hands the keyboard on to the button above',
        (tester) async {
          await world.open(tester);
          await tabTo(tester, part(button));
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pumpAndSettle();

          await tabTo(tester, find.widgetWithText(FilledButton, 'Delete'));
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();

          expect(part(button), findsNothing);
          expect(hasFocus(part(next)), isTrue);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    }
  });

  testWidgets(
    'the button that has opened a dialog gets the focus back',
    (tester) async {
      await world.open(tester);
      for (final name in [
        'addProvider',
        'addModel',
        'keyButton-$openAi',
        'editProvider-$gateway',
        'editModel-$gateway-$llama',
        'deleteModel-$gateway-$llama',
      ]) {
        await tabTo(tester, part(name));
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(dialog, findsOneWidget, reason: name);
        expect(hasFocus(part(name)), isFalse);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(hasFocus(part(name)), isTrue, reason: name);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('have room for all words in every window', (tester) async {
    const name =
        'Gateway of the platform team for the models in our data centre';
    const slug = 'accounts/platform-team/models/llama-4-maverick-instruct';
    usePreferences(name: name, slug: slug, model: slug);
    for (final (window, fontSize) in [
      (const Size(800, 600), 14.0),
      (const Size(980, 600), 20.0),
    ]) {
      for (final locale in AppLocalizations.supportedLocales) {
        Future<void> close() async {
          expect(
            tester.takeException(),
            isNull,
            reason: '$locale in a window of $window',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(dialog, findsNothing);
        }

        await world.open(
          tester,
          window: window,
          menuFontSize: fontSize,
          locale: locale,
        );
        await press(tester, 'editProvider-$gateway');
        await tester.enterText(part('providerNameField'), '');
        await tester.enterText(part('providerBaseUrlField'), 'http://$slug');
        await tester.tap(part('saveProvider'));
        await tester.pumpAndSettle();
        await close();

        await press(tester, 'keyButton-$gateway');
        await close();

        await press(tester, 'addModel');
        await tester.enterText(part('modelDialogSlug'), slug);
        await tester.tap(part('saveModel'));
        await tester.pumpAndSettle();
        await close();

        await press(tester, 'editModel-$gateway-$slug');
        await close();

        await press(tester, 'deleteProvider-$gateway');
        await close();

        await press(tester, 'deleteModel-$gateway-$slug');
        await close();
      }
    }
  });
}
