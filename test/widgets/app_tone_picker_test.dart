import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_tone_picker.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

const AppPalette _palette = AppPalette.light;

void main() {
  setUp(InputModality.ensureListening);

  testWidgets('fills the chosen field and tints the others', (tester) async {
    await tester.pumpWidget(const _Picker(value: CorrectionVariantKind.formal));

    expect(_fillOf(tester, 'Balanced'), _palette.blue.field);
    expect(_fillOf(tester, 'Casual'), _palette.orange.field);
    expect(_fillOf(tester, 'Formal'), _palette.purple.solid);
    expect(_fillOf(tester, 'Concise'), _palette.green.field);
  });

  testWidgets('picks a style with a click', (tester) async {
    await tester.pumpWidget(const _Picker());

    await tester.tap(find.text('Concise'));
    await tester.pumpAndSettle();

    expect(_pickedIn(tester), CorrectionVariantKind.concise);
    expect(_fillOf(tester, 'Concise'), _palette.green.solid);
  });

  testWidgets('is one stop for Tab and picks with the arrows', (tester) async {
    await tester.pumpWidget(const _Picker(value: CorrectionVariantKind.casual));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focused(tester), CorrectionVariantKind.casual);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_pickedIn(tester), CorrectionVariantKind.formal);
    expect(_focused(tester), CorrectionVariantKind.formal);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_pickedIn(tester), CorrectionVariantKind.balanced);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_pickedIn(tester), CorrectionVariantKind.concise);
    expect(_focused(tester), CorrectionVariantKind.concise);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focused(tester), isNull);
    expect(
      Focus.of(tester.element(find.text('After'))).hasPrimaryFocus,
      isTrue,
    );
  });

  testWidgets('shows a style that is read later without any motion', (
    tester,
  ) async {
    final saved = ValueNotifier<CorrectionVariantKind?>(null);
    addTearDown(saved.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: saved,
            builder: (context, value, _) =>
                AppTonePicker(value: value, onChanged: (_) {}),
          ),
        ),
      ),
    );

    saved.value = CorrectionVariantKind.formal;
    await tester.pump();

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('keeps the focus when the first style is picked with a key', (
    tester,
  ) async {
    await tester.pumpWidget(const _Picker());

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(_pickedIn(tester), CorrectionVariantKind.balanced);
    expect(_focused(tester), CorrectionVariantKind.balanced);
  });

  testWidgets('picks the first style with Enter when none is chosen', (
    tester,
  ) async {
    await tester.pumpWidget(const _Picker());

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_pickedIn(tester), isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_pickedIn(tester), CorrectionVariantKind.balanced);
  });

  testWidgets('runs the wave under the pointer only', (tester) async {
    await tester.pumpWidget(const _Picker());

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Casual')));
    await tester.pump();

    expect(_runningIn(tester), [CorrectionVariantKind.casual]);

    await mouse.moveTo(tester.getCenter(find.text('Formal')));
    await tester.pump();
    expect(_runningIn(tester), [CorrectionVariantKind.formal]);

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(_runningIn(tester), isEmpty);
  });

  testWidgets('comes to rest under a pointer that lies still', (tester) async {
    await tester.pumpWidget(const _Picker());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final casual = tester.getCenter(find.text('Casual'));

    await mouse.moveTo(casual);
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    expect(_runningIn(tester), [CorrectionVariantKind.casual]);

    await tester.pumpAndSettle();
    expect(_runningIn(tester), isEmpty);

    await mouse.moveTo(casual + const Offset(2, 0));
    await tester.pump();
    expect(_runningIn(tester), [CorrectionVariantKind.casual]);
  });

  testWidgets('runs the wave of the field that the keyboard is on', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _Picker(value: CorrectionVariantKind.concise),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_runningIn(tester), [CorrectionVariantKind.concise]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_runningIn(tester), [CorrectionVariantKind.balanced]);

    await tester.pumpAndSettle();
    expect(_runningIn(tester), isEmpty);
  });

  testWidgets('is a group of radio buttons for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const _Picker(value: CorrectionVariantKind.balanced),
    );

    expect(find.bySemanticsLabel('Default style'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Balanced')),
      containsSemantics(
        label: 'Balanced',
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        isEnabled: true,
        hasEnabledState: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Casual')),
      containsSemantics(
        label: 'Casual',
        hasCheckedState: true,
        isChecked: false,
      ),
    );
    semantics.dispose();
  });

  testWidgets('cannot be used when it is off', (tester) async {
    await tester.pumpWidget(
      const _Picker(value: CorrectionVariantKind.balanced, isEnabled: false),
    );

    await tester.tap(find.text('Casual'));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(_pickedIn(tester), CorrectionVariantKind.balanced);
    expect(_focused(tester), isNull);
  });

  testWidgets('does not flicker while a choice is being saved', (tester) async {
    Iterable<double> opacities() => tester
        .renderObjectList<RenderOpacity>(
          find.descendant(
            of: find.byType(AppTonePicker),
            matching: find.byType(Opacity),
          ),
        )
        .map((it) => it.opacity);
    Future<void> pump({required bool isEnabled}) => tester.pumpWidget(
      _Picker(value: CorrectionVariantKind.balanced, isEnabled: isEnabled),
    );

    await pump(isEnabled: true);
    await pump(isEnabled: false);
    for (var i = 0; i < 6; i++) {
      expect(opacities(), everyElement(1));
      await tester.pump(const Duration(milliseconds: 16));
    }

    await tester.pumpAndSettle();
    expect(opacities(), List.filled(4, 0.45));
  });

  group('columns', () {
    Future<List<Rect>> fields(
      WidgetTester tester, {
      required double width,
      double menuFontSize = 14,
    }) async {
      await tester.pumpWidget(
        _Picker(width: width, menuFontSize: menuFontSize),
      );
      await tester.pumpAndSettle();
      return [
        for (final tone in CorrectionVariantKind.values)
          tester.getRect(find.byKey(ValueKey(tone))),
      ];
    }

    testWidgets('are four where the names fit', (tester) async {
      final rects = await fields(tester, width: 720);

      expect(rects.map((it) => it.width), everyElement(174));
      expect(rects.map((it) => it.top).toSet(), hasLength(1));
      expect(rects.first.height, 92);
      expect(await fields(tester, width: 654), _standInRows(1));
    });

    testWidgets('have as much room below the name as above the wave', (
      tester,
    ) async {
      final field = (await fields(tester, width: 720)).first;
      final wave = tester.getRect(find.byType(ToneWave).first);
      final name = tester.renderObject<RenderParagraph>(find.text('Balanced'));
      final letters = name.getDryBaseline(
        name.constraints,
        TextBaseline.alphabetic,
      )!;

      final above = wave.top - field.top;
      final below = field.bottom - name.localToGlobal(Offset(0, letters)).dy;
      expect(below, closeTo(above, 1.5));
    });

    testWidgets('are two on a narrow page or with large letters', (
      tester,
    ) async {
      expect(await fields(tester, width: 653), _standInRows(2));
      expect(
        await fields(tester, width: 720, menuFontSize: 20),
        _standInRows(2),
      );
    });

    testWidgets('may change while a field has the focus', (tester) async {
      await tester.pumpWidget(
        const _Picker(
          value: CorrectionVariantKind.formal,
          width: 720,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      await tester.pumpWidget(
        const _Picker(
          value: CorrectionVariantKind.formal,
          width: 500,
        ),
      );
      await tester.pumpAndSettle();

      expect(_focused(tester), CorrectionVariantKind.formal);
    });
  });
}

Matcher _standInRows(int count) => predicate<List<Rect>>(
  (rects) => rects.map((it) => it.top).toSet().length == count,
  'stand in $count rows',
);

Color? _fillOf(WidgetTester tester, String name) {
  final box = tester.widget<Container>(
    find.ancestor(of: find.text(name), matching: find.byType(Container)).first,
  );
  return (box.decoration! as BoxDecoration).color;
}

CorrectionVariantKind? _pickedIn(WidgetTester tester) =>
    tester.widget<AppTonePicker>(find.byType(AppTonePicker)).value;

List<CorrectionVariantKind> _runningIn(WidgetTester tester) => [
  for (final wave in tester.widgetList<ToneWave>(find.byType(ToneWave)))
    if (wave.isRunning) wave.tone,
];

/// The style whose field has the keyboard focus.
CorrectionVariantKind? _focused(WidgetTester tester) {
  for (final tone in CorrectionVariantKind.values) {
    final wave = tester.element(
      find.byWidgetPredicate((it) => it is ToneWave && it.tone == tone),
    );
    if (Focus.of(wave).hasPrimaryFocus) return tone;
  }
  return null;
}

class _Picker extends StatefulWidget {
  const _Picker({
    this.value,
    this.width = 600,
    this.menuFontSize = 14,
    this.isEnabled = true,
  });

  final CorrectionVariantKind? value;
  final double width;
  final double menuFontSize;
  final bool isEnabled;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late CorrectionVariantKind? _value = widget.value;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(menuFontSize: widget.menuFontSize),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: widget.width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTonePicker(
                  value: _value,
                  semanticLabel: 'Default style',
                  onChanged: widget.isEnabled
                      ? (tone) => setState(() => _value = tone)
                      : null,
                ),
                TextButton(onPressed: () {}, child: const Text('After')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
