import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';

import 'control_harness.dart';

void main() {
  Future<void> pumpSelect(
    WidgetTester tester, {
    required ValueChanged<String> onChanged,
    String? value = 'a',
    String? placeholder,
    bool enabled = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: AppPopupSelect<String>(
                value: value,
                placeholder: placeholder,
                enabled: enabled,
                options: const [
                  AppPopupHeader<String>('Group'),
                  AppPopupOption<String>(value: 'a', label: 'Alpha'),
                  AppPopupOption<String>(value: 'b', label: 'Beta'),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows the selected option label', (tester) async {
    await pumpSelect(tester, onChanged: (_) {});
    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('shows the placeholder when nothing matches', (tester) async {
    await pumpSelect(
      tester,
      value: null,
      placeholder: 'Pick one',
      onChanged: (_) {},
    );
    expect(find.text('Pick one'), findsOneWidget);
  });

  testWidgets('gets smaller while it is pressed', (tester) async {
    await pumpSelect(tester, onChanged: (_) {});
    final words = find.text('Alpha');
    final before = tester.getRect(words);

    final press = await tester.startGesture(before.center);
    await tester.pumpAndSettle();
    expect(tester.getRect(words).width, closeTo(0.96 * before.width, 0.1));

    await press.cancel();
    await tester.pumpAndSettle();
    expect(tester.getRect(words), before);
  });

  testWidgets('picking an option reports its value', (tester) async {
    final picked = <String>[];
    await pumpSelect(tester, onChanged: picked.add);

    await tester.tap(find.byType(AppPopupSelect<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta').last);
    await tester.pumpAndSettle();

    expect(picked, ['b']);
  });

  testWidgets('the selected row carries a checkmark', (tester) async {
    await pumpSelect(tester, onChanged: (_) {});

    await tester.tap(find.byType(AppPopupSelect<String>));
    await tester.pumpAndSettle();

    expect(_check, findsOneWidget);
  });

  testWidgets('a group header is not selectable', (tester) async {
    // A selectable header would emit a null value into onChanged from the
    // provider-grouped model picker.
    final picked = <String>[];
    await pumpSelect(tester, onChanged: picked.add);

    await tester.tap(find.byType(AppPopupSelect<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Group').last);
    await tester.pumpAndSettle();

    expect(picked, isEmpty);
    expect(find.text('Beta'), findsOneWidget, reason: 'menu stays open');
  });

  testWidgets('a disabled select does not open', (tester) async {
    final picked = <String>[];
    await pumpSelect(tester, enabled: false, onChanged: picked.add);

    await tester.tap(find.byType(AppPopupSelect<String>));
    await tester.pumpAndSettle();

    expect(find.text('Beta'), findsNothing);
    expect(picked, isEmpty);
  });

  testWidgets('Tab reaches it and the keyboard chooses', (tester) async {
    final picked = <String>[];
    await pumpControl(tester, _ModelSelect(onChanged: picked.add));

    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowUp,
    ]) {
      picked.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(_rows, findsNWidgets(2), reason: '${key.keyLabel} opens it');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, ['b']);
      expect(_rows, findsNothing);
    }
  });

  testWidgets('has the focus again after the menu', (tester) async {
    await pumpControl(tester, _ModelSelect(onChanged: (_) {}));

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(_rows, findsNWidgets(2));
  });

  testWidgets('has the focus again when it is off for a moment', (
    tester,
  ) async {
    await pumpControl(tester, const _SlowSetting());

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta'));
    await tester.pump();
    expect(tester.widget<_ModelSelect>(_select).enabled, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(_rows, findsNothing, reason: 'it is off');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(_rows, findsNWidgets(2));
  });

  testWidgets('is pink as long as nothing is chosen', (tester) async {
    final hue = AppPalette.light.blue;
    Future<void> show(String? value) => pumpControl(
      tester,
      AppHueScope(
        hue: hue,
        child: _ModelSelect(value: value, placeholder: 'Pick one'),
      ),
    );

    await show(null);
    expect(_fill(tester), AppPalette.light.pink.solid);

    await show('a');
    await tester.pump(const Duration(milliseconds: 60));
    final between = _fill(tester);
    await tester.pumpAndSettle();
    expect(_fill(tester), hue.field);
    expect(between, isNot(AppPalette.light.pink.solid));
    expect(between, isNot(hue.field), reason: 'the colour changes smoothly');
  });

  testWidgets('a long name does not break it', (tester) async {
    await pumpControl(
      tester,
      const SizedBox(
        width: 180,
        child: AppPopupSelect<String>(
          value: 'a',
          options: [
            AppPopupOption(
              value: 'a',
              label: 'accounts/fireworks/models/llama-v4-maverick-instruct',
              detail: 'avg 1.8 s',
            ),
          ],
          onChanged: _ignore,
        ),
      ),
      menuFontSize: 20,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(AppPopupSelect<String>));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('the details stand below each other when it is open', (
    tester,
  ) async {
    await pumpControl(
      tester,
      const SizedBox(
        width: 330,
        child: AppPopupSelect<String>(
          value: 'a',
          options: [
            AppPopupOption(value: 'a', label: 'Alpha', detail: '2.1s'),
            AppPopupOption(value: 'b', label: 'Beta', detail: '1.8s'),
          ],
          onChanged: _ignore,
        ),
      ),
    );
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();

    final end = tester.getRect(find.text('2.1s').first).right;
    expect(tester.getRect(find.text('2.1s').last).right, end);
    expect(tester.getRect(find.text('1.8s')).right, end);
    final arrow = find.byWidgetPredicate(
      (widget) => widget is AppIcon && widget.icon == AppIcons.chevronDown,
    );
    expect(tester.getCenter(_check).dx, tester.getCenter(arrow).dx);
  });

  testWidgets('with a name its words are a hint until something is chosen', (
    tester,
  ) async {
    Color? colorOf(String words) =>
        tester.widget<Text>(find.text(words)).style!.color;
    const width = 280.0;
    await pumpControl(
      tester,
      const SizedBox(
        width: width,
        child: _ModelSelect(value: null, placeholder: 'Pick', label: 'Model'),
      ),
    );
    expect(colorOf('Pick'), AppPalette.light.dim);

    await pumpControl(
      tester,
      const SizedBox(
        width: width,
        child: _ModelSelect(label: 'Model'),
      ),
    );
    expect(colorOf('Alpha'), AppPalette.light.ink);
  });

  testWidgets('with a name it looks like a field and is called so', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(
      tester,
      const SizedBox(width: 280, child: _ModelSelect(label: 'Provider')),
    );

    final name = tester.getRect(find.text('Provider'));
    final value = tester.getRect(find.text('Alpha'));
    expect(name.bottom, lessThanOrEqualTo(value.top));
    expect(name.left, value.left);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Provider')),
      matchesSemantics(
        label: 'Provider',
        value: 'Alpha',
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

  testWidgets('with a name it is as high as a field in every size', (
    tester,
  ) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    for (final menuFontSize in [12.0, 14.0, 17.0, 20.0]) {
      await pumpControl(
        tester,
        SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _ModelSelect(label: 'Provider'),
              AppFieldBox(label: 'Model', controller: text),
            ],
          ),
        ),
        menuFontSize: menuFontSize,
      );
      // The letters grow slowly.
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(AppFieldFrameLook).first).height,
        moreOrLessEquals(
          tester.getSize(find.byType(AppFieldFrame)).height,
          epsilon: 0.6,
        ),
        reason: 'in $menuFontSize px',
      );
    }
  });

  testWidgets('with a name it has the fill and the frame of a field', (
    tester,
  ) async {
    await pumpControl(
      tester,
      const SizedBox(width: 280, child: _ModelSelect(label: 'Provider')),
    );
    AppFieldFrameLook look() => tester.widget(
      find.descendant(of: _select, matching: find.byType(AppFieldFrameLook)),
    );
    expect(look().isEnabled, isTrue);
    expect(look().isHovered, isFalse);
    expect(look().hasFocus, isFalse);

    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(_select));
    await tester.pumpAndSettle();
    expect(look().isHovered, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(look().hasFocus, isTrue);
  });
}

final Finder _rows = find.byType(AppMenuRow<String>);

final Finder _select = find.byType(_ModelSelect);

final Finder _check = find.byWidgetPredicate(
  (widget) => widget is AppIcon && widget.icon == AppIcons.check,
);

void _ignore(String _) {}

Color? _fill(WidgetTester tester) {
  final box = tester.widget<Container>(
    find.descendant(of: _select, matching: find.byType(Container)).first,
  );
  return (box.decoration! as BoxDecoration).color;
}

/// A select with two models.
class _ModelSelect extends StatelessWidget {
  const _ModelSelect({
    this.value = 'a',
    this.onChanged = _ignore,
    this.placeholder,
    this.label,
    this.enabled = true,
  });

  final String? value;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final String? label;
  final bool enabled;

  @override
  Widget build(BuildContext context) => AppPopupSelect<String>(
    value: value,
    options: const [
      AppPopupHeader('Group'),
      AppPopupOption(value: 'a', label: 'Alpha'),
      AppPopupOption(value: 'b', label: 'Beta'),
    ],
    onChanged: onChanged,
    placeholder: placeholder,
    label: label,
    enabled: enabled,
  );
}

/// A setting whose select is off for a moment after every choice.
class _SlowSetting extends StatefulWidget {
  const _SlowSetting();

  @override
  State<_SlowSetting> createState() => _SlowSettingState();
}

class _SlowSettingState extends State<_SlowSetting> {
  String _value = 'a';
  bool _isSaving = false;

  Future<void> _save(String value) async {
    setState(() {
      _value = value;
      _isSaving = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) =>
      _ModelSelect(value: _value, onChanged: _save, enabled: !_isSaving);
}
