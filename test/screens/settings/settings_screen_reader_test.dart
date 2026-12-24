import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';

import '../../services/saved_target_profiles.dart';
import '../spoken_screen.dart';
import 'settings_page_harness.dart';

/// Somebody who has added something wherever that is possible, so that every
/// row of the settings has all its buttons.
final Map<String, Object> _busy = {
  'api_provider': 'custom:acme',
  'openai_model': 'writer-1',
  'llm_custom_providers': [
    jsonEncode({
      'id': 'custom:acme',
      'displayName': 'Acme',
      'baseUrl': 'https://llm.example/v1',
    }),
  ],
  'llm_custom_models': [
    jsonEncode({'provider': 'custom:acme', 'slug': 'writer-1'}),
    jsonEncode({'provider': 'custom:acme', 'slug': 'writer-2'}),
  ],
  'llm_hidden_models': ['custom:acme::writer-2'],
  'target_profile_custom_profiles': jsonEncode([
    ownProfile('custom:letters', name: 'Letters').toJson(),
  ]),
  'target_profile_selected_id': 'custom:letters',
  'target_profile_selection_confirmed': true,
};

/// What VoiceOver finds in the settings.
void main() {
  Future<SettingsPageHarness> pump(
    WidgetTester tester,
    SettingsSectionId section, {
    bool isPermitted = true,
  }) async {
    final page = SettingsPageHarness(tester, section, saved: _busy);
    page.native.answers.addAll({
      'checkAccessibilityPermissions': () => isPermitted,
      'getStoredCustomProviderApiKey': () => 'key',
    });
    await page.pump(window: const Size(1180, 2400));
    return page;
  }

  for (final section in SettingsSectionId.values) {
    testWidgets('every button of the page ${section.name} has a name', (
      tester,
    ) async {
      await pump(tester, section);

      expect(namelessOn(tester), isEmpty);
    });
  }

  testWidgets('every button beside a missing permission has a name', (
    tester,
  ) async {
    await pump(tester, SettingsSectionId.permissions, isPermitted: false);

    expect(namelessOn(tester), isEmpty);
  });

  /// Opens the dialog behind [button] and listens to it.
  Future<void> expectDialogIsHeard(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.pumpAndSettle();

    final dialog = tester.widget<AppDialogShell>(find.byType(AppDialogShell));
    expect(namelessOn(tester), isEmpty);
    expect([
      for (final it in spokenOn(tester)) it.label,
    ], contains(startsWith(dialog.title)));
  }

  for (final (section, button) in const [
    (SettingsSectionId.aiProvider, 'apiProvider-addProvider'),
    (SettingsSectionId.aiProvider, 'apiProvider-addModel'),
    (SettingsSectionId.aiProvider, 'apiProvider-editProvider-custom:acme'),
    (SettingsSectionId.aiProvider, 'apiProvider-deleteProvider-custom:acme'),
    (SettingsSectionId.aiProvider, 'apiProvider-keyButton-custom:acme'),
    (SettingsSectionId.language, 'targetProfilePickerButton'),
    (SettingsSectionId.language, 'newTargetProfileButton'),
    (SettingsSectionId.language, 'editSelectedTargetProfileButton'),
    (SettingsSectionId.language, 'deleteTargetProfile-custom:letters'),
    (SettingsSectionId.shortcuts, 'shortcuts-change-correction'),
    (SettingsSectionId.shortcuts, 'shortcuts-reset'),
  ]) {
    testWidgets('the dialog behind $button is heard', (tester) async {
      await pump(tester, section);
      await expectDialogIsHeard(tester, find.byKey(Key(button)));
    });
  }

  testWidgets('the editor of the prompt is heard', (tester) async {
    await pump(tester, SettingsSectionId.advanced);
    await expectDialogIsHeard(tester, find.text('Edit'));
  });
}
