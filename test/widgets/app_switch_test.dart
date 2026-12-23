import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_switch.dart';

import 'control_harness.dart';

void main() {
  testWidgets('is a Switch for the code around it', (tester) async {
    await pumpControl(tester, AppSwitch(value: true, onChanged: (_) {}));

    final control = tester.widget<Switch>(find.byType(AppSwitch));

    expect(control.value, isTrue);
    expect(control.onChanged, isNotNull);
    expect(tester.getSize(find.byType(AppSwitch)), AppSwitch.size);
  });

  testWidgets('a click, Space, and Enter change it', (tester) async {
    await pumpControl(tester, const _Setting());

    await tester.tap(find.byType(AppSwitch));
    await tester.pumpAndSettle();
    expect(_isOn(tester), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(_isOn(tester), isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_isOn(tester), isTrue);
  });

  testWidgets('does nothing without onChanged', (tester) async {
    await pumpControl(
      tester,
      const AppSwitch(value: false, onChanged: null),
    );

    await tester.tap(find.byType(AppSwitch));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the focus while the setting is being saved', (
    tester,
  ) async {
    await pumpControl(tester, const _Setting(saves: true));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(AppSwitch)).onChanged, isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(_isOn(tester), isTrue, reason: 'it was off when Space came');

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(_isOn(tester), isFalse);
  });

  testWidgets('the knob slides to the other end', (tester) async {
    await pumpControl(tester, const _Setting());
    final track = tester.getRect(find.byType(AppSwitch));
    expect(_knob(tester).left, track.left + 4);

    await tester.tap(find.byType(AppSwitch));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_knob(tester).left, greaterThan(track.left + 4));
    expect(_knob(tester).right, lessThan(track.right - 4));

    await tester.pumpAndSettle();
    expect(_knob(tester).right, track.right - 4);
  });

  testWidgets('is mirrored in a right-to-left language', (tester) async {
    await pumpControl(
      tester,
      const AppSwitch(value: true, onChanged: null),
      locale: const Locale('ar'),
    );

    expect(
      _knob(tester).left,
      tester.getRect(find.byType(AppSwitch)).left + 4,
    );
  });

  testWidgets('takes the colour of its scope when it is on', (tester) async {
    final hue = AppPalette.light.green;
    await pumpControl(
      tester,
      AppHueScope(hue: hue, child: const _Setting()),
    );
    expect(_track(tester), isNot(hue.solid));

    await tester.tap(find.byType(AppSwitch));
    await tester.pumpAndSettle();

    expect(_track(tester), hue.solid);
  });

  testWidgets('tells a screen reader its state', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(
      tester,
      Semantics(label: 'Updates', child: const _Setting()),
    );
    final control = find.bySemanticsLabel('Updates');

    expect(
      tester.getSemantics(control),
      matchesSemantics(
        label: 'Updates',
        hasToggledState: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );

    await tester.tap(find.byType(AppSwitch));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(control),
      matchesSemantics(
        label: 'Updates',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });
}

bool _isOn(WidgetTester tester) =>
    tester.widget<Switch>(find.byType(AppSwitch)).value;

Rect _knob(WidgetTester tester) => tester.getRect(
  find.descendant(
    of: find.byType(AppSwitch),
    matching: find.byType(AnimatedContainer),
  ),
);

Color? _track(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(AppSwitch),
        matching: find.byType(DecoratedBox),
      ),
    )
    .map((box) => box.decoration)
    .whereType<BoxDecoration>()
    .first
    .color;

/// A setting with a switch. With [saves] the switch is off for a moment after
/// every change.
class _Setting extends StatefulWidget {
  const _Setting({this.saves = false});

  final bool saves;

  @override
  State<_Setting> createState() => _SettingState();
}

class _SettingState extends State<_Setting> {
  bool _isOn = false;
  bool _isSaving = false;

  Future<void> _set(bool value) async {
    setState(() {
      _isOn = value;
      _isSaving = widget.saves;
    });
    if (!widget.saves) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) =>
      AppSwitch(value: _isOn, onChanged: _isSaving ? null : _set);
}
