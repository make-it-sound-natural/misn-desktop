import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_model_dialog.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';

import 'provider_test_support.dart';

void main() {
  final providers = [
    listing(openRouter, 'OpenRouter'),
    listing(openAi, 'OpenAI'),
    listing(gateway, 'Gateway'),
  ];
  const duplicate = ModelCatalogValidationException(
    CatalogValidationReason.modelSlugDuplicate,
    'In the words of the service',
  );

  /// Opens the dialog for a new model, or for the model [oldSlug].
  Future<List<ModelValues?>> open(
    WidgetTester tester, {
    ProviderListing? provider,
    String? oldSlug,
    ModelCatalogValidationException? problem,
    Future<void>? answer,
  }) => openDialog(
    tester,
    (context) => showProviderModelDialog(
      context,
      provider: provider,
      providers: oldSlug == null ? providers : const [],
      oldSlug: oldSlug,
      save: (_) async {
        await answer;
        if (problem != null) throw problem;
      },
    ),
  );

  Future<void> save(WidgetTester tester) async {
    await tester.tap(part('saveModel'));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String provider) async {
    await tester.tap(part('modelDialogProvider'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(provider).last);
    await tester.pumpAndSettle();
  }

  AppPopupSelect<String> selectOf(WidgetTester tester) =>
      tester.widget(part('modelDialogProvider'));

  group('a new model', () {
    testWidgets('belongs to the given provider at first', (tester) async {
      final results = await open(tester, provider: providers[1]);
      expect(selectOf(tester).value, openAi);
      expect(isTypingIn(tester, 'modelDialogSlug'), isTrue);

      await tester.enterText(part('modelDialogSlug'), ' gpt-7 ');
      await save(tester);

      expect(results, [(provider: providers[1], slug: 'gpt-7')]);
    });

    testWidgets('has two fields that are equally high', (tester) async {
      await open(tester, provider: providers[1]);

      final frames = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(AppFieldFrameLook),
      );
      expect(frames, findsNWidgets(2));
      expect(
        tester.getSize(frames.first).height,
        closeTo(tester.getSize(frames.last).height, 0.5),
      );
    });

    testWidgets('needs a provider', (tester) async {
      final results = await open(tester);
      expect(find.text('Select a provider'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(part('saveModel')).onPressed,
        isNull,
      );
      await tester.enterText(part('modelDialogSlug'), 'llama-4');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(results, isEmpty);

      await choose(tester, 'Gateway');
      expect(textIn(tester, 'modelDialogSlug'), 'llama-4');
      await save(tester);

      expect(results, [(provider: providers.last, slug: 'llama-4')]);
    });

    testWidgets('is not lost with a press beside it once a provider is '
        'chosen', (tester) async {
      const beside = Offset(20, 300);
      final results = await open(tester, provider: providers[1]);

      await choose(tester, 'Gateway');
      await tester.tapAt(beside);
      await tester.pumpAndSettle();
      expect(selectOf(tester).value, gateway);

      await choose(tester, 'OpenAI');
      await tester.tapAt(beside);
      await tester.pumpAndSettle();
      expect(results, [null]);
    });

    testWidgets('has a name as its provider writes it', (tester) async {
      await open(tester);
      expect(find.text('Format: model-id'), findsOneWidget);

      await choose(tester, 'OpenRouter');
      expect(find.text('Format: provider/model-id'), findsOneWidget);

      await choose(tester, 'OpenAI');
      expect(find.text('Format: model-id'), findsOneWidget);
    });

    for (final (reason, message) in [
      (CatalogValidationReason.modelSlugRequired, 'Model slug is required.'),
      (
        CatalogValidationReason.modelSlugDuplicate,
        'A model with this slug already exists.',
      ),
      (CatalogValidationReason.notMutable, 'In the words of the service'),
    ]) {
      testWidgets('that is refused with $reason can be corrected', (
        tester,
      ) async {
        final results = await open(
          tester,
          provider: providers.first,
          problem: ModelCatalogValidationException(
            reason,
            'In the words of the service',
          ),
        );

        await save(tester);
        expect(results, isEmpty);
        expect(
          find.descendant(
            of: part('modelDialogError'),
            matching: find.text(message),
          ),
          findsOneWidget,
        );
        expect(isTypingIn(tester, 'modelDialogSlug'), isTrue);

        await tester.enterText(part('modelDialogSlug'), 'llama-4');
        await tester.pump();
        expect(part('modelDialogError'), findsNothing);
      });
    }

    testWidgets('is saved while the list of providers is open', (tester) async {
      final answer = Completer<void>();
      final results = await open(
        tester,
        provider: providers.first,
        answer: answer.future,
      );
      await tester.enterText(part('modelDialogSlug'), 'llama-4');
      await save(tester);
      await tester.tap(part('modelDialogProvider'));
      await tester.pumpAndSettle();
      expect(find.text('Gateway'), findsOneWidget);

      answer.complete();
      await tester.pumpAndSettle();

      expect(find.text('Gateway'), findsNothing);
      expect(find.byType(AppDialogShell), findsNothing);
      expect(results, [(provider: providers.first, slug: 'llama-4')]);
    });

    testWidgets('may exist already at another provider', (tester) async {
      await open(tester, provider: providers.first, problem: duplicate);
      await save(tester);
      expect(part('modelDialogError'), findsOneWidget);

      await choose(tester, 'Gateway');

      expect(part('modelDialogError'), findsNothing);
    });
  });

  testWidgets('a saved model gets another name but no other provider', (
    tester,
  ) async {
    final results = await open(
      tester,
      provider: providers.last,
      oldSlug: 'llama-4',
    );
    expect(find.text('Edit Model'), findsOneWidget);
    expect(find.text('Gateway'), findsOneWidget);
    expect(part('modelDialogProvider'), findsNothing);
    expect(textIn(tester, 'modelDialogSlug'), 'llama-4');

    await tester.enterText(part('modelDialogSlug'), 'llama-5');
    await save(tester);

    expect(results, [(provider: providers.last, slug: 'llama-5')]);
  });
}
