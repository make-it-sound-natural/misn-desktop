import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/llm_provider_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_notes.dart';

import '../../../widgets/control_harness.dart';

void main() {
  ProviderListing openAi({ApiKeyStatus keyStatus = ApiKeyStatus.saved}) =>
      ProviderListing(
        entry: const LlmProviderEntry(
          id: 'openai',
          displayName: 'OpenAI',
          baseUrl: '',
          isBuiltIn: true,
        ),
        keyStatus: keyStatus,
        refusal: null,
        models: const [],
      );

  group('a refused key', () {
    Future<List<String>> pumpNote(
      WidgetTester tester, {
      ApiKeyStatus keyStatus = ApiKeyStatus.saved,
      String reason = 'Incorrect API key provided.',
    }) async {
      final asked = <String>[];
      await pumpControl(
        tester,
        RefusedKeyNote(
          provider: openAi(keyStatus: keyStatus),
          reason: reason,
          onChangeKey: () => asked.add('key'),
        ),
      );
      return asked;
    }

    testWidgets('is explained in the words of the provider', (tester) async {
      final asked = await pumpNote(tester);

      expect(find.text('OpenAI rejected your API key.'), findsOneWidget);
      expect(
        find.textContaining('(Incorrect API key provided) for OpenAI.'),
        findsOneWidget,
        reason: 'the sentence goes on after these words',
      );
      await tester.tap(find.text('Change API key'));
      expect(asked, ['key']);
    });

    testWidgets('cannot be changed while the Keychain is locked', (
      tester,
    ) async {
      final asked = await pumpNote(tester, keyStatus: ApiKeyStatus.locked);

      await tester.tap(find.text('Change API key'));

      expect(asked, isEmpty);
    });

    testWidgets('may have a long explanation', (tester) async {
      await pumpNote(tester, reason: 'invalid_request_error: ${'x' * 900}');

      expect(tester.takeException(), isNull);
    });
  });

  group('what is missing', () {
    /// Shows the note and says what its button asks for.
    Future<List<String>> pumpNote(
      WidgetTester tester,
      MissingSetup missing, {
      ProviderListing? provider,
    }) async {
      final asked = <String>[];
      await pumpControl(
        tester,
        MissingSetupNote(
          missing: missing,
          provider: provider,
          onAddModel: () => asked.add('model'),
          onSetKey: (provider) => asked.add('key of ${provider.name}'),
        ),
      );
      return asked;
    }

    testWidgets('is a model when there is none', (tester) async {
      final asked = await pumpNote(tester, MissingSetup.models);

      expect(find.text('No models yet'), findsOneWidget);
      expect(find.text('Add a model to run rewrites.'), findsOneWidget);
      await tester.tap(find.text('Add Model'));
      expect(asked, ['model']);
    });

    testWidgets('is a visible model when all are hidden', (tester) async {
      await pumpNote(tester, MissingSetup.visibleModels);

      expect(find.text('All models are hidden'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('is the key of the provider', (tester) async {
      final asked = await pumpNote(
        tester,
        MissingSetup.key,
        provider: openAi(keyStatus: ApiKeyStatus.missing),
      );

      expect(find.text('OpenAI'), findsOneWidget);
      expect(find.text('API key required for corrections'), findsOneWidget);
      await tester.tap(find.text('Set API key'));
      expect(asked, ['key of OpenAI']);
    });

    testWidgets('is the Keychain, which only the user can unlock', (
      tester,
    ) async {
      await pumpNote(
        tester,
        MissingSetup.keychain,
        provider: openAi(keyStatus: ApiKeyStatus.locked),
      );

      expect(find.text('Keychain unavailable'), findsOneWidget);
      expect(find.textContaining('the key for OpenAI'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
