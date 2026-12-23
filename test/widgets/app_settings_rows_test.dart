import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double width = 720,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(menuFontSize: 14),
      home: Material(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );

  testWidgets('hairlines stand between rows only', (tester) async {
    await pump(
      tester,
      const AppSettingsRows(
        children: [
          AppSettingsRow(title: 'One'),
          AppSettingsRow(title: 'Two'),
          AppSettingsRow(title: 'Three'),
        ],
      ),
    );

    final lines = find.byType(AppSettingsDivider);
    expect(lines, findsNWidgets(2));
    for (final (i, title) in ['Two', 'Three'].indexed) {
      expect(
        tester.getTopLeft(find.text(title)).dy -
            tester.getBottomLeft(lines.at(i)).dy,
        20,
      );
    }
  });

  testWidgets('a group is a heading with its note and its buttons', (
    tester,
  ) async {
    await pump(
      tester,
      AppSettingsGroup(
        title: 'Providers and models',
        note: 'API keys are stored in macOS Keychain.',
        actions: [
          OutlinedButton(onPressed: () {}, child: const Text('Add provider')),
          OutlinedButton(onPressed: () {}, child: const Text('Add model')),
        ],
      ),
    );

    final title = tester.getRect(find.text('Providers and models'));
    final note = tester.getRect(find.textContaining('API keys'));
    final first = tester.getRect(find.byType(OutlinedButton).first);
    final second = tester.getRect(find.byType(OutlinedButton).last);
    expect(tester.getTopLeft(find.byType(AppSettingsDivider)).dy, 12);
    expect(title.topLeft, const Offset(0, 43));
    expect(note.top, title.bottom + 4);
    expect(first.topLeft, Offset(0, note.bottom + 16));
    expect(second.left, first.right + 8);
    expect(
      tester.getBottomLeft(find.byType(AppSettingsGroup)).dy,
      first.bottom + 18,
    );
    expect(
      tester.getSemantics(find.text('Providers and models')),
      matchesSemantics(label: 'Providers and models', isHeader: true),
    );
    expect(
      tester.widget<Text>(find.textContaining('API keys')).data,
      'API keys are stored in macOS Keychain.',
    );
    expect(
      DefaultTextStyle.of(
        tester.element(find.textContaining('API keys')),
      ).style.color,
      AppPalette.light.dim,
    );
  });

  testWidgets('the buttons of a group wrap', (tester) async {
    await pump(
      tester,
      AppSettingsGroup(
        title: 'Anbieter und Modelle',
        actions: [
          for (final label in ['Anbieter hinzufügen', 'Modell hinzufügen'])
            OutlinedButton(onPressed: () {}, child: Text(label)),
        ],
      ),
      width: 240,
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.byType(OutlinedButton).last),
      tester.getBottomLeft(find.byType(OutlinedButton).first) +
          const Offset(0, 8),
    );
  });
}
