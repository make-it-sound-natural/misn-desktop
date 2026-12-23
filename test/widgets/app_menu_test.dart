import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_escape_dismiss.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';

import 'control_harness.dart';

const List<AppMenuEntry<String>> _models = [
  AppMenuHeading('OpenAI'),
  AppMenuItem(value: 'luna', label: 'gpt-6-luna', detail: 'avg 1.8 s'),
  AppMenuItem(value: 'terra', label: 'gpt-6.1-terra'),
  AppMenuHeading('Anthropic'),
  AppMenuItem(value: 'haiku', label: 'claude-haiku-5-5'),
  AppMenuItem(value: 'sonnet', label: 'claude-sonnet-5-5'),
];

void main() {
  group('the place', () {
    testWidgets('is below the button and at least as wide', (tester) async {
      await pumpControl(tester, const _Opener(width: 400));

      await _open(tester);

      final button = tester.getRect(find.byType(_Opener));
      final menu = _menu(tester);
      expect(menu.topLeft, button.bottomLeft + const Offset(0, 8));
      expect(menu.width, 400);
    });

    testWidgets('grows with its words when the button is narrow', (
      tester,
    ) async {
      await pumpControl(tester, const _Opener(width: 40));

      await _open(tester);

      expect(_menu(tester).width, greaterThan(200));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ends where the button ends, and has the given width', (
      tester,
    ) async {
      await pumpControl(
        tester,
        const _Opener(width: 100, menuWidth: 280, alignsEnd: true),
      );

      await _open(tester);

      final button = tester.getRect(find.byType(_Opener));
      final menu = _menu(tester);
      expect(menu.width, 280);
      expect(menu.right, button.right);
    });

    testWidgets('is mirrored in a right-to-left language', (tester) async {
      await pumpControl(
        tester,
        const _Opener(width: 100, menuWidth: 280),
        locale: const Locale('ar'),
      );

      await _open(tester);

      expect(
        _menu(tester).right,
        tester.getRect(find.byType(_Opener)).right,
      );
    });

    testWidgets('is above the button when there is more room', (tester) async {
      await pumpControl(
        tester,
        const _Opener(),
        alignment: const Alignment(0, 0.8),
      );

      await _open(tester);

      final button = tester.getRect(find.byType(_Opener));
      expect(_menu(tester).bottom, button.top - 8);
    });

    testWidgets('never leaves the window', (tester) async {
      for (final alignment in [Alignment.topRight, Alignment.bottomLeft]) {
        await pumpControl(
          tester,
          const _Opener(width: 100, menuWidth: 280),
          window: const Size(320, 240),
          alignment: alignment,
        );

        await _open(tester);

        final inside = (Offset.zero & const Size(320, 240)).deflate(8);
        final menu = _menu(tester);
        expect(inside.expandToInclude(menu), inside);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('follows the button when the window changes its size', (
      tester,
    ) async {
      await pumpControl(tester, const _Opener());
      await _open(tester);

      tester.view.physicalSize = const Size(900, 600);
      await tester.pumpAndSettle();

      final button = tester.getRect(find.byType(_Opener));
      expect(_menu(tester).topLeft, button.bottomLeft + const Offset(0, 8));
    });

    testWidgets('closes when another app comes to the front', (tester) async {
      final results = <String?>[];
      await pumpControl(
        tester,
        _Opener(selected: 'luna', onClosed: results.add),
      );
      await _open(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await tester.pumpAndSettle();

      expect(_isOpen, isFalse);
      expect(results, [null]);
    });

    testWidgets('closes when the button goes away', (tester) async {
      await pumpControl(tester, const _Opener());
      await _open(tester);

      await pumpControl(tester, const SizedBox());
      await tester.pumpAndSettle();

      expect(_isOpen, isFalse);
    });
  });

  group('the keyboard', () {
    testWidgets('moves between the choices and passes over the titles', (
      tester,
    ) async {
      await pumpControl(tester, const _Opener(selected: 'terra'));
      await _open(tester);
      expect(_active(tester), 'terra');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_active(tester), 'haiku');

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(_active(tester), 'luna');

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_active(tester), 'sonnet');
    });

    testWidgets('begins at the first choice when none is chosen', (
      tester,
    ) async {
      await pumpControl(tester, const _Opener());
      await _open(tester);
      expect(_active(tester), isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();

      expect(_active(tester), 'luna');
    });

    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      testWidgets('${key.keyLabel} chooses', (tester) async {
        final results = <String?>[];
        await pumpControl(tester, _Opener(onClosed: results.add));
        await _open(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();

        expect(results, ['sonnet']);
        expect(_isOpen, isFalse);
      });
    }

    testWidgets('a key with ⌘ belongs to the page below', (tester) async {
      final results = <String?>[];
      final keys = <LogicalKeyboardKey>[];
      await pumpControl(
        tester,
        Focus(
          onKeyEvent: (_, event) {
            if (event.logicalKey != LogicalKeyboardKey.enter) {
              return KeyEventResult.ignored;
            }
            keys.add(event.logicalKey);
            return KeyEventResult.handled;
          },
          child: _Opener(selected: 'luna', onClosed: results.add),
        ),
      );
      await _open(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pumpAndSettle();
      expect(_isOpen, isTrue, reason: 'nobody knows ⌘C');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();

      expect(_isOpen, isFalse);
      expect(results, [null]);
      expect(keys.first, LogicalKeyboardKey.enter);
    });

    testWidgets('⌥↵ and ⌃↵ choose nothing', (tester) async {
      final results = <String?>[];
      await pumpControl(
        tester,
        _Opener(selected: 'luna', onClosed: results.add),
      );
      await _open(tester);

      for (final other in [
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.controlLeft,
      ]) {
        await tester.sendKeyDownEvent(other);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(other);
      }
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(_isOpen, isTrue);
    });

    for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.tab]) {
      testWidgets('${key.keyLabel} closes the menu', (tester) async {
        final results = <String?>[];
        await pumpControl(
          tester,
          _Opener(selected: 'luna', onClosed: results.add),
        );
        await _open(tester);

        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();

        expect(results, [null]);
        expect(_isOpen, isFalse);
        expect(_buttonHasFocus(tester), isTrue);
      });
    }

    testWidgets('typed letters go to the first word that fits', (
      tester,
    ) async {
      await pumpControl(tester, const _Opener(selected: 'luna'));
      await _open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(_active(tester), 'haiku');

      // The next letter does not belong to a word typed long ago.
      await tester.pump(const Duration(milliseconds: 800));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      for (final key in [
        LogicalKeyboardKey.keyP,
        LogicalKeyboardKey.keyT,
        LogicalKeyboardKey.minus,
        LogicalKeyboardKey.digit6,
        LogicalKeyboardKey.period,
      ]) {
        await tester.sendKeyEvent(key, character: key.keyLabel.toLowerCase());
      }
      await tester.pump();
      expect(_active(tester), 'terra');
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a key that is still held chooses nothing', (tester) async {
      final results = <String?>[];
      await pumpControl(
        tester,
        _Opener(selected: 'luna', onClosed: results.add),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(_isOpen, isTrue);
    });

    testWidgets('Escape leaves the dialog below open', (tester) async {
      await pumpControl(tester, const _DialogOpener());
      await tester.tap(find.text('Dialog'));
      await tester.pumpAndSettle();
      await _open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_isOpen, isFalse);
      expect(find.byType(_Opener), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(_Opener), findsNothing);
    });
  });

  group('the pointer', () {
    testWidgets('shares the active row with the arrow keys', (tester) async {
      await pumpControl(tester, const _Opener(selected: 'luna'));
      await _open(tester);
      final mouse = await addMouse(tester);

      await mouse.moveTo(tester.getCenter(find.text('claude-haiku-5-5')));
      await tester.pump();
      expect(_active(tester), 'haiku');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_active(tester), 'sonnet');

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(_active(tester), 'sonnet', reason: 'leaving changes nothing');
    });

    testWidgets('a row that opens below a resting pointer stays quiet', (
      tester,
    ) async {
      await pumpControl(tester, const _Opener(selected: 'luna'));
      final mouse = await addMouse(tester);
      final button = tester.getRect(find.byType(_Opener));
      await mouse.moveTo(button.bottomLeft + const Offset(60, 150));
      await tester.pump();

      await _openWithKeyboard(tester);

      expect(_active(tester), 'luna');
    });

    testWidgets('a click chooses', (tester) async {
      final results = <String?>[];
      await pumpControl(tester, _Opener(onClosed: results.add));
      await _open(tester);

      await tester.tap(find.text('gpt-6.1-terra'));
      await tester.pumpAndSettle();

      expect(results, ['terra']);
      expect(_buttonHasFocus(tester), isTrue);
    });

    testWidgets('a click on a title chooses nothing', (tester) async {
      await pumpControl(tester, const _Opener());
      await _open(tester);

      await tester.tap(find.text('Anthropic'));
      await tester.pumpAndSettle();

      expect(_isOpen, isTrue);
    });

    testWidgets('a click elsewhere closes the menu and still counts there', (
      tester,
    ) async {
      final results = <String?>[];
      var clicks = 0;
      await pumpControl(
        tester,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Opener(onClosed: results.add),
            TextButton(onPressed: () => clicks++, child: const Text('Other')),
          ],
        ),
      );
      await _open(tester);

      await tester.tap(find.text('Other'));
      await tester.pumpAndSettle();

      expect(results, [null]);
      expect(_isOpen, isFalse);
      expect(clicks, 1);
    });

    testWidgets('a click on the button closes the menu', (tester) async {
      final results = <String?>[];
      await pumpControl(tester, _Opener(onClosed: results.add));
      await _open(tester);

      await tester.tapAt(tester.getCenter(find.byType(_Opener)));
      await tester.pumpAndSettle();

      expect(results, [null]);
      expect(_isOpen, isFalse);
    });
  });

  group('a long menu', () {
    final many = [
      for (var i = 0; i < 40; i++) AppMenuItem(value: 'm$i', label: 'Model $i'),
    ];

    testWidgets('scrolls and shows the chosen row when it opens', (
      tester,
    ) async {
      await pumpControl(tester, _Opener(entries: many, selected: 'm30'));
      await _open(tester);

      expect(_menu(tester).height, lessThan(720));
      _expectClear(tester, 'Model 30');
      expect(tester.takeException(), isNull);
    });

    testWidgets('scrolls with the arrow keys', (tester) async {
      await pumpControl(tester, _Opener(entries: many, selected: 'm0'));
      await _open(tester);

      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      _expectClear(tester, 'Model 20');

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(
        tester.getRect(find.text('Model 0')).top,
        greaterThan(_menu(tester).top),
      );
    });
  });

  group('the waves', () {
    final tones = [
      for (final tone in CorrectionVariantKind.values)
        AppMenuItem(value: tone.name, label: tone.wireValue, tone: tone),
    ];

    testWidgets('only the one in the active row travels', (tester) async {
      await pumpControl(tester, _Opener(entries: tones));
      await tester.tap(find.byType(_Opener));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.hasRunningAnimations, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(tester.hasRunningAnimations, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });

    testWidgets('come to rest when the menu is left open', (tester) async {
      await pumpControl(
        tester,
        _Opener(entries: tones, selected: tones.first.value),
      );
      await _open(tester);

      expect(_isOpen, isTrue);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('is there at once when macOS asks for less motion', (
    tester,
  ) async {
    await pumpControl(tester, const _Opener(), reducesMotion: true);

    await tester.tap(find.byType(_Opener));
    await tester.pump();
    await tester.pump();

    expect(tester.hasRunningAnimations, isFalse);
    expect(
      tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('gpt-6-luna'),
              matching: find.byType(FadeTransition),
            ),
          )
          .every((fade) => fade.opacity.value == 1),
      isTrue,
    );
  });

  testWidgets('tells a screen reader what is chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(tester, const _Opener(selected: 'terra'));
    await _open(tester);

    expect(find.bySemanticsLabel('Model'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('gpt-6.1-terra')),
      matchesSemantics(
        label: 'gpt-6.1-terra',
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('OpenAI')),
      matchesSemantics(label: 'OpenAI', isHeader: true),
    );
    semantics.dispose();
  });
}

bool get _isOpen => find
    .byWidgetPredicate((widget) => widget is AppMenuRow)
    .evaluate()
    .isNotEmpty;

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byType(_Opener));
  await tester.pumpAndSettle();
  expect(_isOpen, isTrue);
}

Future<void> _openWithKeyboard(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  expect(_isOpen, isTrue);
}

bool _buttonHasFocus(WidgetTester tester) =>
    Focus.of(tester.element(find.text('Open'))).hasFocus;

/// The box of the open menu.
Rect _menu(WidgetTester tester) => tester.getRect(
  find
      .ancestor(
        of: find.byWidgetPredicate((widget) => widget is AppMenuRow).first,
        matching: find.byType(ClipRRect),
      )
      .first,
);

/// The value of the row that Enter would choose.
String? _active(WidgetTester tester) => tester
    .widgetList<AppMenuRow<String>>(find.byType(AppMenuRow<String>))
    .where((row) => row.isActive)
    .singleOrNull
    ?.item
    .value;

/// Expects that a row is in sight and not faded.
void _expectClear(WidgetTester tester, String label) {
  final row = tester.getRect(
    find.ancestor(
      of: find.text(label),
      matching: find.byType(AppMenuRow<String>),
    ),
  );
  final menu = _menu(tester);
  expect(row.top, greaterThanOrEqualTo(menu.top + 28));
  expect(row.bottom, lessThanOrEqualTo(menu.bottom - 44));
}

/// A button that opens a menu.
class _Opener extends StatefulWidget {
  const _Opener({
    this.entries = _models,
    this.selected,
    this.width = 200,
    this.menuWidth,
    this.alignsEnd = false,
    this.onClosed,
  });

  final List<AppMenuEntry<String>> entries;
  final String? selected;
  final double width;
  final double? menuWidth;
  final bool alignsEnd;
  final ValueChanged<String?>? onClosed;

  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  final FocusNode _focus = FocusNode();

  Future<void> _open() async {
    _focus.requestFocus();
    final value = await showAppMenu<String>(
      context: context,
      entries: widget.entries,
      semanticLabel: 'Model',
      selected: widget.selected,
      width: widget.menuWidth,
      alignsEnd: widget.alignsEnd,
    );
    widget.onClosed?.call(value);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: 40,
    child: TextButton(
      focusNode: _focus,
      onPressed: _open,
      child: const Text('Open', maxLines: 1),
    ),
  );
}

/// A button that opens a dialog with an [_Opener].
class _DialogOpener extends StatelessWidget {
  const _DialogOpener();

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => const Dialog(
        child: AppDialogEscapeDismiss<void>(child: _Opener()),
      ),
    ),
    child: const Text('Dialog'),
  );
}
