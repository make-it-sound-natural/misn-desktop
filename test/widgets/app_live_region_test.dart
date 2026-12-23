import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/auth_failure_panel.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_field_note.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

import 'control_harness.dart';

/// What VoiceOver has been told since the last question, an urgent message
/// with an exclamation mark.
List<String> said(WidgetTester tester) => [
  for (final it in tester.takeAnnouncements())
    it.assertiveness == Assertiveness.assertive ? '${it.message}!' : it.message,
];

void main() {
  const palette = AppPalette.light;

  testWidgets('an alert is said when it appears and when it changes', (
    tester,
  ) async {
    Future<void> show(String? message) => pumpControl(
      tester,
      AppLiveRegion.alert(message: message, child: Text(message ?? '')),
    );

    await show(null);
    expect(said(tester), isEmpty);
    await show('Wrong key');
    expect(said(tester), ['Wrong key!']);
    await show('Wrong key');
    expect(said(tester), isEmpty);
    await show(null);
    expect(said(tester), isEmpty);
    await show('Wrong key');
    expect(said(tester), ['Wrong key!']);
  });

  testWidgets('a status is said only when it changes', (tester) async {
    Future<void> show(String message) => pumpControl(
      tester,
      AppLiveRegion.status(message: message, child: Text(message)),
    );

    await show('Up to date');
    expect(said(tester), isEmpty);
    await show('Checking');
    await show('Up to date');
    expect(said(tester), ['Checking', 'Up to date']);
  });

  testWidgets('without a screen reader nothing is sent', (tester) async {
    await pumpControl(
      tester,
      const AppLiveRegion.alert(message: 'Wrong key', child: Text('Wrong key')),
    );

    expect(tester.takeAnnouncements(), isEmpty);
  }, semanticsEnabled: false);

  testWidgets('the parts of the app say what comes by itself', (tester) async {
    await pumpControl(
      tester,
      AppNote(title: 'OpenAI', message: 'Key refused', hue: palette.red),
    );
    expect(said(tester), ['OpenAI\nKey refused!']);

    await pumpControl(
      tester,
      AppNote(message: 'A key is missing', hue: palette.pink),
    );
    expect(said(tester), isEmpty, reason: 'only a hint');

    await pumpControl(tester, const AppFieldNote(text: 'Taken', isNews: true));
    expect(said(tester), ['Taken!']);
    await pumpControl(tester, const AppFieldNote(text: 'For example Mistral'));
    expect(said(tester), isEmpty, reason: 'only a hint');

    for (final state in ['Just now', 'Checking']) {
      await pumpControl(
        tester,
        AppSettingsRow(title: 'Updates', subtitle: state, isLive: true),
      );
    }
    expect(said(tester), ['Updates\nChecking']);

    await pumpControl(
      tester,
      AuthFailurePanel(
        providerName: 'OpenAI',
        message: 'Incorrect API key provided',
        onCheckKey: () {},
        onRetry: () {},
        onHeight: (_) {},
      ),
    );
    expect(said(tester).single, endsWith('\nIncorrect API key provided!'));
  });

  testWidgets('a message is said once, an error at once', (tester) async {
    addTearDown(dismissAppToast);
    await pumpControl(
      tester,
      const AppToastTarget(
        placement: AppToastPlacement.below,
        child: SizedBox.expand(),
      ),
    );
    final context = tester.element(find.byType(AppToastTarget));

    showAppToast(context, 'Copied');
    await tester.pump(const Duration(seconds: 1));
    showAppToast(context, 'No connection', kind: AppToastKind.error);
    await tester.pump(const Duration(seconds: 1));

    expect(said(tester), ['Copied', 'No connection!']);
    dismissAppToast();
    await tester.pumpAndSettle();
  });
}
