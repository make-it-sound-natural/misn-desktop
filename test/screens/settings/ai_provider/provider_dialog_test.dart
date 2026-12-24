import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_dialog.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';

import 'provider_test_support.dart';

void main() {
  const nameError = 'Provider name is required.';
  const urlError = 'Base URL must be a valid HTTPS URL.';

  /// What the dialog has saved.
  late List<ProviderValues> saves;

  setUp(() => saves = []);

  Future<List<ProviderValues?>> open(
    WidgetTester tester, {
    ProviderListing? old,
    Exception? problem,
  }) => openDialog(
    tester,
    (context) => showProviderDialog(
      context,
      old: old,
      save: (values) async {
        saves.add(values);
        if (problem != null) throw problem;
      },
    ),
  );

  Future<void> fill(
    WidgetTester tester, {
    String? name,
    String? url,
    String? key,
  }) async {
    for (final (field, text) in [
      ('providerNameField', name),
      ('providerBaseUrlField', url),
      ('providerKeyField', key),
    ]) {
      if (text != null) await tester.enterText(part(field), text);
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(part('saveProvider'));
    await tester.pumpAndSettle();
  }

  AppFieldBox boxOf(WidgetTester tester, String name) =>
      tester.widget(part(name));

  /// The line below a field that says [text] because something is wrong.
  Finder errorLine(String text) => find.descendant(
    of: part('providerDialogError'),
    matching: find.text(text),
  );

  group('a new provider', () {
    testWidgets('begins with its name', (tester) async {
      await open(tester);

      expect(find.text('Add Provider'), findsNWidgets(2));
      expect(find.text('You can add it later'), findsOneWidget);
      final key = tester.widget<TextField>(
        find.descendant(
          of: part('providerKeyField'),
          matching: find.byType(TextField),
        ),
      );
      expect(key.obscureText, isTrue);
      expect(isTypingIn(tester, 'providerNameField'), isTrue);
    });

    testWidgets('is saved without the spaces around the values', (
      tester,
    ) async {
      final results = await open(tester);
      await fill(
        tester,
        name: ' Team ',
        url: ' https://llm.example.com/v1 ',
        key: ' secret\n',
      );

      await save(tester);

      const values = (
        name: 'Team',
        baseUrl: 'https://llm.example.com/v1',
        key: 'secret',
      );
      expect(saves, [values]);
      expect(results, [values]);
    });

    testWidgets('shows everything that is wrong at once', (tester) async {
      final results = await open(tester);

      await fill(tester, name: ' ', url: 'http://localhost');
      await save(tester);
      expect(saves, isEmpty);
      expect(results, isEmpty);
      expect(errorLine(nameError), findsOneWidget);
      expect(isTypingIn(tester, 'providerNameField'), isTrue);

      final otherError = tester.element(errorLine(urlError));
      await fill(tester, name: 'Team');
      await tester.pumpAndSettle();
      expect(find.text(nameError), findsNothing);
      expect(
        tester.element(errorLine(urlError)),
        same(otherError),
        reason: 'a screen reader would read a new one while the user types',
      );

      await save(tester);
      expect(isTypingIn(tester, 'providerBaseUrlField'), isTrue);

      await fill(tester, url: 'https://localhost');
      await tester.pumpAndSettle();
      expect(part('providerDialogError'), findsNothing);
      await save(tester);
      expect(results.single?.baseUrl, 'https://localhost');
    });

    testWidgets('needs a name with a letter or a digit of any script', (
      tester,
    ) async {
      final results = await open(tester);
      await fill(tester, name: '?!', url: 'https://llm.example.com');

      await save(tester);
      expect(
        errorLine('Provider name must contain letters or numbers.'),
        findsOneWidget,
      );
      expect(saves, isEmpty);

      await fill(tester, name: 'Мой сервер');
      await save(tester);
      expect(results.single?.name, 'Мой сервер');
    });

    testWidgets('needs an address that one can append a path to', (
      tester,
    ) async {
      await open(tester);
      await fill(tester, name: 'Team');

      for (final (url, problem) in [
        ('', 'Base URL is required.'),
        ('  ', 'Base URL is required.'),
        ('llm.example.com/v1', urlError),
        ('http://llm.example.com/v1', urlError),
        ('https://', urlError),
        ('https:llm.example.com', urlError),
        ('https://llm.example.com/v1?key=1', urlError),
        ('https://llm.example.com/v1#chat', urlError),
        ('https://llm.example.com:port', urlError),
        ('https://llm example.com/v1', urlError),
        ('https://llm.example.com/my models', urlError),
      ]) {
        await fill(tester, url: url);
        await tester.pump();
        expect(part('providerDialogError'), findsNothing);

        await save(tester);
        expect(errorLine(problem), findsOneWidget, reason: url);
      }
      expect(saves, isEmpty);
    });

    for (final (reason, message, field) in [
      (
        CatalogValidationReason.providerNameRequired,
        nameError,
        'providerNameField',
      ),
      (
        CatalogValidationReason.providerNameInvalid,
        'Provider name must contain letters or numbers.',
        'providerNameField',
      ),
      (
        CatalogValidationReason.providerUrlRequired,
        'Base URL is required.',
        'providerBaseUrlField',
      ),
      (
        CatalogValidationReason.providerUrlInvalid,
        urlError,
        'providerBaseUrlField',
      ),
      (
        CatalogValidationReason.notMutable,
        'In the words of the service',
        'providerNameField',
      ),
    ]) {
      testWidgets('that is refused with $reason says it at the $field', (
        tester,
      ) async {
        final results = await open(
          tester,
          problem: ProviderCatalogValidationException(
            reason,
            'In the words of the service',
          ),
        );
        await fill(tester, name: 'Team', url: 'https://llm.example.com');

        await save(tester);

        expect(results, isEmpty);
        expect(boxOf(tester, field).error, message);
        expect(errorLine(message), findsOneWidget);
        expect(isTypingIn(tester, field), isTrue);
        expect(textIn(tester, 'providerNameField'), 'Team');
      });
    }

    testWidgets('loses nothing when the Keychain refuses the key', (
      tester,
    ) async {
      final results = await open(tester, problem: lockedKeychain);
      await fill(
        tester,
        name: 'Team',
        url: 'https://llm.example.com',
        key: 'secret',
      );

      await save(tester);

      expect(results, isEmpty);
      expect(errorLine('Keychain unavailable'), findsOneWidget);
      expect(boxOf(tester, 'providerKeyField').error, isNotNull);
      expect(isTypingIn(tester, 'providerKeyField'), isTrue);
      expect(textIn(tester, 'providerNameField'), 'Team');
      expect(textIn(tester, 'providerBaseUrlField'), 'https://llm.example.com');
      expect(textIn(tester, 'providerKeyField'), 'secret');
    });
  });

  group('a saved provider', () {
    testWidgets('keeps its key without showing it', (tester) async {
      final results = await open(tester, old: listing(gateway, 'Gateway'));

      expect(find.text('Edit Provider'), findsOneWidget);
      expect(textIn(tester, 'providerNameField'), 'Gateway');
      expect(
        textIn(tester, 'providerBaseUrlField'),
        'https://llm.example.com/v1',
      );
      expect(textIn(tester, 'providerKeyField'), isEmpty);
      expect(find.text('Leave empty to keep the saved key'), findsOneWidget);

      await fill(tester, name: 'Gateway EU');
      await save(tester);
      expect(results, [
        (
          name: 'Gateway EU',
          baseUrl: 'https://llm.example.com/v1',
          key: '',
        ),
      ]);
    });

    testWidgets('without a key can get one', (tester) async {
      await open(
        tester,
        old: listing(gateway, 'Gateway', keyStatus: ApiKeyStatus.missing),
      );

      expect(find.text('You can add it later'), findsOneWidget);
      expect(boxOf(tester, 'providerKeyField').enabled, isTrue);
    });

    testWidgets('can get another name while the Keychain is locked', (
      tester,
    ) async {
      final results = await open(
        tester,
        old: listing(gateway, 'Gateway', keyStatus: ApiKeyStatus.locked),
      );
      expect(boxOf(tester, 'providerKeyField').enabled, isFalse);
      expect(find.text('Keychain unavailable'), findsOneWidget);
      expect(find.text('Leave empty to keep the saved key'), findsNothing);

      await fill(tester, name: 'Gateway EU');
      await save(tester);

      expect(results.single?.name, 'Gateway EU');
    });
  });
}
