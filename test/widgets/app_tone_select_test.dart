import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_tone_select.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

import 'control_harness.dart';

void main() {
  testWidgets('keeps its width whatever is chosen', (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      final widths = <double>{};
      for (final tone in CorrectionVariantKind.values) {
        await pumpControl(
          tester,
          _Setting(tone),
          locale: locale,
          menuFontSize: 20,
        );
        widths.add(tester.getSize(find.byType(AppToneSelect)).width);
      }
      expect(widths, hasLength(1), reason: '$locale');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('gets smaller while it is pressed', (tester) async {
    await pumpControl(tester, const _Setting(CorrectionVariantKind.balanced));
    final name = find.text('Balanced');
    final before = tester.getRect(name);

    final press = await tester.startGesture(before.center);
    await tester.pumpAndSettle();
    expect(tester.getRect(name).width, closeTo(0.96 * before.width, 0.1));

    await press.cancel();
    await tester.pumpAndSettle();
    expect(tester.getRect(name), before);
  });

  testWidgets('the menu offers all styles with their waves', (tester) async {
    await pumpControl(
      tester,
      const _Setting(CorrectionVariantKind.balanced),
      alignment: Alignment.topRight,
    );
    await tester.tap(find.byType(AppToneSelect));
    await tester.pumpAndSettle();

    final rows = tester.widgetList<AppMenuRow<CorrectionVariantKind>>(_rows);
    expect([
      for (final row in rows) row.item.value,
    ], CorrectionVariantKind.values);
    expect(
      [
        for (final row in rows)
          if (row.isChosen) row.item.value,
      ],
      [CorrectionVariantKind.balanced],
    );
    expect(
      tester.widgetList<ToneWave>(_wavesInMenu).map((wave) => wave.tone),
      CorrectionVariantKind.values,
    );
    expect(tester.getRect(_rows.first).width, 280 - 2 * 6);
  });

  testWidgets('the menu has room for every name on one line', (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final size in <double>[12, 13, 14, 20]) {
        await pumpControl(
          tester,
          const _Setting(CorrectionVariantKind.balanced),
          alignment: Alignment.topRight,
          locale: locale,
          menuFontSize: size,
        );
        await tester.tap(find.byType(AppToneSelect));
        await tester.pumpAndSettle();

        final heights = {
          for (final row in _rows.evaluate()) row.size!.height,
        };
        expect(heights, hasLength(1), reason: '$locale, $size');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the wave of the row below the pointer travels', (tester) async {
    await pumpControl(tester, const _Setting(CorrectionVariantKind.balanced));
    await tester.tap(find.byType(AppToneSelect));
    await tester.pumpAndSettle();
    final mouse = await addMouse(tester);

    await mouse.moveTo(tester.getCenter(_rows.last));
    await tester.pump();

    expect(
      [
        for (final wave in tester.widgetList<ToneWave>(_wavesInMenu))
          if (wave.isRunning) wave.tone,
      ],
      [CorrectionVariantKind.values.last],
    );
    await tester.pumpAndSettle();
  });

  testWidgets('shows the choice in its colour', (tester) async {
    await pumpControl(tester, const _Setting(CorrectionVariantKind.balanced));
    final other = CorrectionVariantKind.values.last;

    await tester.tap(find.byType(AppToneSelect));
    await tester.pumpAndSettle();
    await tester.tap(_rows.last);
    await tester.pumpAndSettle();

    expect(_rows, findsNothing);
    expect(
      tester.widget<AppToneSelect>(find.byType(AppToneSelect)).value,
      other,
    );
    expect(_fill(tester), AppPalette.light.ofTone(other).field);
  });

  testWidgets('works with the keyboard', (tester) async {
    await pumpControl(
      tester,
      _Setting(CorrectionVariantKind.values.first),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(
      tester.widget<AppToneSelect>(find.byType(AppToneSelect)).value,
      CorrectionVariantKind.values[1],
    );
  });

  testWidgets('tells a screen reader what it is for', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(tester, const _Setting(CorrectionVariantKind.balanced));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(AppToneSelect)),
    )!;

    expect(
      tester.getSemantics(find.bySemanticsLabel(l10n.autoApplyVariant)),
      matchesSemantics(
        label: l10n.autoApplyVariant,
        value: l10n.correctionVariantLabel(CorrectionVariantKind.balanced),
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasExpandedState: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });
}

final Finder _rows = find.byType(AppMenuRow<CorrectionVariantKind>);

final Finder _wavesInMenu = find.descendant(
  of: _rows,
  matching: find.byType(ToneWave),
);

Color? _fill(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(AppToneSelect),
        matching: find.byType(DecoratedBox),
      ),
    )
    .map((box) => box.decoration)
    .whereType<ShapeDecoration>()
    .where((decoration) => decoration.shape is StadiumBorder)
    .map((decoration) => decoration.color)
    .nonNulls
    .single;

class _Setting extends StatefulWidget {
  const _Setting(this.initial);

  final CorrectionVariantKind initial;

  @override
  State<_Setting> createState() => _SettingState();
}

class _SettingState extends State<_Setting> {
  late CorrectionVariantKind _tone = widget.initial;

  @override
  void didUpdateWidget(_Setting oldWidget) {
    super.didUpdateWidget(oldWidget);
    _tone = widget.initial;
  }

  @override
  Widget build(BuildContext context) => AppToneSelect(
    value: _tone,
    onChanged: (tone) => setState(() => _tone = tone),
  );
}
