import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/segment_row.dart';

import 'control_harness.dart';

const _levels = ['None', 'Low (default)', 'Medium', 'High'];

void main() {
  group('choosing', () {
    testWidgets('a click reports another choice only', (tester) async {
      final chosen = <String>[];
      await pumpControl(tester, _Setting(onChanged: chosen.add));

      await tester.tap(find.text('Low (default)'));
      await tester.pumpAndSettle();
      expect(chosen, isEmpty, reason: 'it was chosen already');

      await tester.tap(find.text('High'));
      await tester.pumpAndSettle();
      expect(chosen, ['High']);
    });

    testWidgets('a click on the chosen one is reported apart', (tester) async {
      final chosen = <String>[];
      var again = 0;
      await pumpControl(
        tester,
        _Setting(
          onChanged: chosen.add,
          onChosenAgain: () => again++,
          saves: true,
        ),
      );

      await tester.tap(find.text('Low (default)'));
      await tester.pump();
      expect(again, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(again, 2);
      expect(chosen, isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(chosen, ['Medium']);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(again, 2, reason: 'it is off while the choice is being saved');
      await tester.pumpAndSettle();
    });

    testWidgets('the arrow keys move and choose, around the ends', (
      tester,
    ) async {
      final chosen = <String>[];
      await pumpControl(tester, _Setting(onChanged: chosen.add));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);

      for (final key in [
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowUp,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }

      expect(chosen, ['Medium', 'High', 'None', 'High', 'Medium']);
    });

    testWidgets('left and right are mirrored in a right-to-left language', (
      tester,
    ) async {
      final chosen = <String>[];
      await pumpControl(
        tester,
        _Setting(onChanged: chosen.add),
        locale: const Locale('ar'),
      );
      expect(
        tester.getCenter(find.text('None')).dx,
        greaterThan(tester.getCenter(find.text('High')).dx),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(chosen, ['Medium', 'Low (default)']);
    });

    testWidgets('Tab reaches the chosen one and then leaves', (tester) async {
      await pumpControl(
        tester,
        const Column(
          children: [
            _Setting(),
            _Setting(selected: 'High'),
          ],
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(_focused(), 'Low (default)');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(_focused(), 'High');
    });

    testWidgets('Tab reaches the first one when nothing is chosen', (
      tester,
    ) async {
      final chosen = <String>[];
      await pumpControl(
        tester,
        _Setting(selected: null, onChanged: chosen.add),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(_focused(), 'None');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(chosen, ['None']);
    });

    testWidgets('does nothing when it is off', (tester) async {
      await pumpControl(tester, const _Row(selected: 'Medium'));

      await tester.tap(find.text('High'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_fill(tester), _place(tester, 'Medium'));
    });

    testWidgets('keeps the focus while the choice is being saved', (
      tester,
    ) async {
      final chosen = <String>[];
      await pumpControl(
        tester,
        _Setting(onChanged: chosen.add, saves: true),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(
        tester.widget<_Row>(find.byType(_Row)).onChanged,
        isNull,
        reason: 'it is off while the choice is being saved',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(chosen, ['Medium']);
      expect(_focused(), 'Medium');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(chosen, ['Medium', 'High']);
    });
  });

  group('the fill', () {
    testWidgets('slides to another choice', (tester) async {
      await pumpControl(tester, const _Setting(selected: 'None'));
      final from = _place(tester, 'None');
      final to = _place(tester, 'High');
      expect(_fill(tester), from, reason: 'at first it is just there');

      await tester.tap(find.text('High'));
      await tester.pump();
      expect(_fill(tester), from);

      var before = from;
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        final now = _fill(tester);
        expect(now.left, greaterThan(before.left));
        expect(now.right, lessThan(to.right));
        before = now;
      }

      await tester.pumpAndSettle();
      expect(_fill(tester), to);
    });

    testWidgets('goes on from where it is when the choice changes again', (
      tester,
    ) async {
      await pumpControl(tester, const _Setting(selected: 'None'));
      await tester.tap(find.text('High'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final onTheWay = _fill(tester);

      await tester.tap(find.text('None'));
      await tester.pump();

      expect(_fill(tester), onTheWay);
    });

    testWidgets('does not slide when the window changes its size', (
      tester,
    ) async {
      await pumpControl(tester, const _Setting(isExpanded: true));
      final before = _fill(tester);

      tester.view.physicalSize = const Size(900, 720);
      await tester.pump();

      expect(_fill(tester), isNot(before));
      expect(_fill(tester), _place(tester, 'Low (default)'));
    });

    testWidgets('does not slide in from nowhere', (tester) async {
      await pumpControl(tester, const _Setting(selected: null));
      expect(find.byType(SegmentRow), isNot(paints..rrect()));

      await tester.tap(find.text('Medium'));
      await tester.pump();

      expect(_fill(tester), _place(tester, 'Medium'));
    });

    testWidgets('shows a value that is read later without any motion', (
      tester,
    ) async {
      final saved = ValueNotifier<String?>(null);
      addTearDown(saved.dispose);
      await pumpControl(
        tester,
        ValueListenableBuilder(
          valueListenable: saved,
          builder: (context, value, _) => _Row(selected: value),
        ),
      );

      saved.value = 'Medium';
      await tester.pump();

      expect(_fill(tester), _place(tester, 'Medium'));
      expect(_colorOf(tester, 'Medium'), AppPalette.light.page);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('keeps the focus when the first choice is made with a key', (
      tester,
    ) async {
      await pumpControl(tester, const _Setting(selected: null));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();

      expect(_focused(), 'Low (default)');
      expect(_fill(tester), _place(tester, 'Low (default)'));
    });

    testWidgets('does not slide when macOS asks for less motion', (
      tester,
    ) async {
      await pumpControl(tester, const _Setting(), reducesMotion: true);

      await tester.tap(find.text('High'));
      await tester.pump();

      expect(_fill(tester), _place(tester, 'High'));
      expect(_colorOf(tester, 'High'), AppPalette.light.page);
      expect(_colorOf(tester, 'Low (default)'), AppPalette.light.ink);
    });
  });

  group('the size', () {
    testWidgets('all choices share the width when it is expanded', (
      tester,
    ) async {
      await pumpControl(
        tester,
        const SizedBox(width: 720, child: _Setting(isExpanded: true)),
      );

      expect(tester.getSize(find.byType(_Row)), const Size(720, 46));
      expect(_place(tester, 'High').right, 712);
    });

    testWidgets('is as wide as its words otherwise', (tester) async {
      await pumpControl(
        tester,
        const SizedBox(
          width: 720,
          child: Align(alignment: Alignment.topLeft, child: _Setting()),
        ),
      );

      expect(tester.getSize(find.byType(_Row)).width, lessThan(500));
    });

    testWidgets('an even number stands in two columns when it is narrow', (
      tester,
    ) async {
      await pumpControl(tester, const SizedBox(width: 300, child: _Setting()));

      final [none, low, medium, high] = [
        for (final level in _levels) _place(tester, level),
      ];
      expect(low.top, none.top);
      expect(medium.topLeft, none.bottomLeft);
      expect(high.topLeft, none.bottomRight);
      expect(_fill(tester), low);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an odd number stands in one column when it is narrow', (
      tester,
    ) async {
      await pumpControl(
        tester,
        const SizedBox(
          width: 300,
          child: _Setting(
            levels: ['Standard (default)', 'Fast · 2×', 'Ultrafast · 6×'],
            selected: 'Fast · 2×',
          ),
        ),
      );

      expect(
        _place(tester, 'Fast · 2×').topLeft,
        _place(tester, 'Standard (default)').bottomLeft,
      );
      expect(
        _place(tester, 'Ultrafast · 6×').topLeft,
        _place(tester, 'Fast · 2×').bottomLeft,
      );
    });

    testWidgets('two columns never break a word', (tester) async {
      await pumpControl(
        tester,
        const SizedBox(
          width: 220,
          child: _Setting(
            levels: ['Aus', 'Datenschutzerklärung'],
            selected: 'Aus',
          ),
        ),
      );

      expect(
        _place(tester, 'Datenschutzerklärung').topLeft,
        _place(tester, 'Aus').bottomLeft,
      );
      expect(tester.getSize(find.text('Datenschutzerklärung')).height, 20);
    });
  });

  testWidgets('answers the pointer without a move', (tester) async {
    Color? filmOn(String level) =>
        (tester
                    .widget<AnimatedContainer>(
                      find.ancestor(
                        of: find.text(level),
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .decoration!
                as BoxDecoration)
            .color;
    await pumpControl(tester, const _Setting(saves: true));
    final solid = AppHueScope.of(tester.element(find.text('High'))).solid;
    final before = _place(tester, 'High');
    expect(filmOn('High'), isNull);

    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(find.text('High')));
    await tester.pumpAndSettle();
    expect(filmOn('High'), solid.withValues(alpha: 0.09));
    expect(_place(tester, 'High'), before);

    await mouse.down(tester.getCenter(find.text('High')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(filmOn('High'), solid.withValues(alpha: 0.16));

    await mouse.up();
    await tester.pump();
    expect(filmOn('High'), isNull, reason: 'it is chosen, and off');
    await tester.pumpAndSettle();
    expect(filmOn('High'), isNull, reason: 'it is chosen');
  });

  testWidgets('tells a screen reader what is chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(tester, const _Setting(levels: ['Low', 'High']));

    Matcher isChoice({required bool isChosen}) => matchesSemantics(
      label: 'High',
      hasCheckedState: true,
      isChecked: isChosen,
      isInMutuallyExclusiveGroup: true,
      hasEnabledState: true,
      isEnabled: true,
      isFocusable: true,
      hasTapAction: true,
      hasFocusAction: true,
    );
    final choice = find.text('High');
    expect(tester.getSemantics(choice), isChoice(isChosen: false));

    await tester.tap(choice);
    await tester.pumpAndSettle();

    expect(tester.getSemantics(choice), isChoice(isChosen: true));
    expect(find.bySemanticsLabel('Level'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('tells a screen reader what a choice leads to', (tester) async {
    final semantics = tester.ensureSemantics();
    const hint = 'Higher levels take longer.';
    await pumpControl(
      tester,
      AppSegmentedControl<int>(
        semanticLabel: 'Level',
        semanticHint: hint,
        segments: const [AppSegment(value: 1, label: 'Low')],
        selected: 1,
        onChanged: (_) {},
      ),
    );

    final control = tester.getSemantics(find.byType(AppSegmentedControl<int>));
    expect(control.getSemanticsData().label, 'Level');
    expect(control.getSemanticsData().hint, hint);
    semantics.dispose();
  });

  testWidgets('takes the colours of its scope', (tester) async {
    final hue = AppPalette.light.orange;
    await pumpControl(
      tester,
      AppHueScope(hue: hue, child: const _Setting()),
    );

    expect(
      find.byType(SegmentRow),
      paints..rrect(color: hue.solid),
    );
    expect(_colorOf(tester, 'Low (default)'), hue.onSolid);
    expect(_colorOf(tester, 'High'), AppPalette.light.ink);
  });
}

/// The word on the choice that has the focus.
String? _focused() {
  final words = find.descendant(
    of: find.byElementPredicate(
      (element) => element == FocusManager.instance.primaryFocus?.context,
    ),
    matching: find.byType(Text),
  );
  return (words.evaluate().single.widget as Text).data;
}

/// The place of a choice, seen from the row of all.
Rect _place(WidgetTester tester, String level) {
  final row = tester.getTopLeft(find.byType(SegmentRow));
  final word = tester.renderObject<RenderBox>(find.text(level));
  RenderObject? choice = word;
  while (choice != null && choice.parentData is! SegmentParentData) {
    choice = choice.parent;
  }
  final box = choice! as RenderBox;
  return (box.localToGlobal(Offset.zero) - row) & box.size;
}

/// The place where the fill is painted, seen from the row of all.
Rect _fill(WidgetTester tester) {
  Rect? fill;
  expect(
    find.byType(SegmentRow),
    paints..something((method, arguments) {
      if (method != #drawRRect) return false;
      fill = (arguments.first as RRect).outerRect;
      return true;
    }),
  );
  return fill!;
}

Color? _colorOf(WidgetTester tester, String level) =>
    tester.widget<Text>(find.text(level)).style!.color;

/// A setting with some levels.
class _Setting extends StatefulWidget {
  const _Setting({
    this.levels = _levels,
    this.selected = 'Low (default)',
    this.onChanged,
    this.onChosenAgain,
    this.isExpanded = false,
    this.saves = false,
  });

  final List<String> levels;
  final String? selected;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onChosenAgain;
  final bool isExpanded;

  /// Whether the control is off for a moment after every choice.
  final bool saves;

  @override
  State<_Setting> createState() => _SettingState();
}

class _SettingState extends State<_Setting> {
  late String? _selected = widget.selected;
  bool _isSaving = false;

  Future<void> _choose(String level) async {
    widget.onChanged?.call(level);
    setState(() {
      _selected = level;
      _isSaving = widget.saves;
    });
    if (!widget.saves) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) => _Row(
    levels: widget.levels,
    selected: _selected,
    onChanged: _isSaving ? null : _choose,
    onChosenAgain: widget.onChosenAgain,
    isExpanded: widget.isExpanded,
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.selected,
    this.levels = _levels,
    this.onChanged,
    this.onChosenAgain,
    this.isExpanded = false,
  });

  final List<String> levels;
  final String? selected;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onChosenAgain;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) => AppSegmentedControl<String>(
    semanticLabel: 'Level',
    segments: [
      for (final level in levels) AppSegment(value: level, label: level),
    ],
    selected: selected,
    onChanged: onChanged,
    onChosenAgain: onChosenAgain,
    isExpanded: isExpanded,
  );
}
