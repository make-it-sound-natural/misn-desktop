import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_key_dialog.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';

import 'provider_test_support.dart';

void main() {
  const removeHint = 'Saving an empty field removes the saved key';

  /// Opens the dialog for OpenAI.
  Future<List<String?>> open(
    WidgetTester tester, {
    ApiKeyStatus keyStatus = ApiKeyStatus.saved,
    Future<void> Function(String key)? save,
  }) => openDialog(
    tester,
    (context) => showProviderKeyDialog(
      context,
      provider: listing(openAi, 'OpenAI', keyStatus: keyStatus),
      save: save ?? (_) async {},
    ),
  );

  Future<void> saveKey(WidgetTester tester) async {
    await tester.tap(part('saveKey'));
    await tester.pumpAndSettle();
  }

  testWidgets('asks for a key that is missing', (tester) async {
    await open(tester, keyStatus: ApiKeyStatus.missing);

    expect(find.text('Set API key'), findsOneWidget);
    expect(
      find.text('OpenAI · stored locally in the macOS Keychain'),
      findsOneWidget,
    );
    expect(find.text(removeHint), findsNothing);
    expect(isTypingIn(tester, 'keyDialogField'), isTrue);
  });

  testWidgets('does not show the key, neither the old nor the new one', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Change API key'), findsOneWidget);
    expect(textIn(tester, 'keyDialogField'), isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
  });

  testWidgets('saves the key without the spaces around it', (tester) async {
    final saves = <String>[];
    final results = await open(tester, save: (key) async => saves.add(key));
    await tester.enterText(part('keyDialogField'), ' sk-new\n');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(saves, ['sk-new']);
    expect(results, ['sk-new']);
  });

  testWidgets('removes a saved key when the field is empty', (tester) async {
    final results = await open(tester);
    expect(find.text(removeHint), findsOneWidget);

    await saveKey(tester);

    expect(results, ['']);
  });

  testWidgets('does not remove the saved key with Enter', (tester) async {
    // The Enter that has opened the dialog can still be held down.
    final saves = <String>[];
    final results = await open(tester, save: (key) async => saves.add(key));

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(saves, isEmpty);
    expect(results, isEmpty);
    expect(find.text(removeHint), findsOneWidget);
    expect(isTypingIn(tester, 'keyDialogField'), isTrue);
  });

  testWidgets('keeps the new key when the Keychain refuses it', (tester) async {
    var isLocked = true;
    final results = await open(
      tester,
      save: (_) async {
        if (isLocked) throw lockedKeychain;
      },
    );
    await tester.enterText(part('keyDialogField'), 'sk-new');

    await saveKey(tester);
    expect(results, isEmpty);
    expect(find.text('Keychain unavailable'), findsOneWidget);
    expect(textIn(tester, 'keyDialogField'), 'sk-new');
    expect(isTypingIn(tester, 'keyDialogField'), isTrue);

    isLocked = false;
    await saveKey(tester);
    expect(results, ['sk-new']);
  });

  testWidgets('forgets the problem as soon as the user types', (tester) async {
    await open(tester, save: (_) async => throw lockedKeychain);
    await saveKey(tester);

    await tester.enterText(part('keyDialogField'), 'sk-new');
    await tester.pump();

    expect(find.text('Keychain unavailable'), findsNothing);
    expect(find.text(removeHint), findsOneWidget);
  });
}
