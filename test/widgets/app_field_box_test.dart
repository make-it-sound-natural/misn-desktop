import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/app_field_note.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

void main() {
  const palette = AppPalette.light;
  final hue = palette.onRaised(palette.blue);
  final box = find.byType(AppFieldBox);
  late TextEditingController text;

  setUp(() => text = TextEditingController());
  tearDown(() => text.dispose());

  Future<void> pumpField(
    WidgetTester tester,
    AppFieldBox field, {
    TextDirection direction = TextDirection.ltr,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        home: Material(
          child: AppHueScope(
            hue: hue,
            child: Directionality(
              textDirection: direction,
              child: Center(child: SizedBox(width: 420, child: field)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  EditableText inputOf(WidgetTester tester) =>
      tester.widget(find.byType(EditableText));

  /// The fill and the frame of the box when everything has come to rest.
  (Color, BorderSide) lookOf(WidgetTester tester) {
    final container = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byType(AppFieldFrame),
        matching: find.byType(AnimatedContainer),
      ),
    );
    final fill = container.decoration! as BoxDecoration;
    final frame = container.foregroundDecoration! as BoxDecoration;
    return (fill.color!, (frame.border! as Border).top);
  }

  testWidgets('a click on the name starts to type', (tester) async {
    await pumpField(tester, AppFieldBox(label: 'Name', controller: text));

    await tester.tap(find.text('Name'), warnIfMissed: false);
    await tester.pump();

    expect(inputOf(tester).focusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('screen readers get the name and the line below', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpField(
      tester,
      AppFieldBox(label: 'Key', controller: text, note: 'Optional'),
    );
    expect(
      tester.getSemantics(find.byType(TextField)),
      containsSemantics(label: 'Key', hint: 'Optional', isTextField: true),
    );

    await pumpField(
      tester,
      AppFieldBox(
        label: 'Key',
        controller: text,
        note: 'Optional',
        error: 'Wrong key',
        obscureText: true,
      ),
    );
    expect(
      tester.getSemantics(find.byType(TextField)),
      containsSemantics(label: 'Key', hint: 'Wrong key', isObscured: true),
    );
    expect(
      tester.getSemantics(find.text('Wrong key')),
      containsSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('nothing moves when something is wrong or gets the focus', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    AppFieldBox field({String? error}) => AppFieldBox(
      label: 'Name',
      controller: text,
      focusNode: focus,
      error: error,
    );
    text.text = 'words';
    await pumpField(tester, field());
    final size = tester.getSize(box);
    final place = tester.getRect(find.byType(EditableText));

    await pumpField(tester, field(error: 'Required'));
    expect(tester.getSize(box), size);
    expect(tester.getRect(find.byType(EditableText)), place);

    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.getSize(box), size);
    expect(tester.getRect(find.byType(EditableText)), place);
  });

  testWidgets('the line below takes the same room when it is empty', (
    tester,
  ) async {
    for (
      var menuFontSize = AppDefaults.menuFontSizeMin;
      menuFontSize <= AppDefaults.menuFontSizeMax;
      menuFontSize++
    ) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(menuFontSize: menuFontSize),
          home: const Column(
            children: [
              AppFieldNote(),
              AppFieldNote(text: 'Required'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final [empty, full] = [
        for (final note in find.byType(AppFieldNote).evaluate())
          note.size!.height,
      ];

      expect(empty, full, reason: 'menu font $menuFontSize');
    }
  });

  testWidgets('a frame shows where one types', (tester) async {
    await pumpField(tester, AppFieldBox(label: 'Name', controller: text));
    expect(lookOf(tester).$1, hue.field);
    expect(lookOf(tester).$2.color.a, 0);

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(lookOf(tester).$1, hue.field);
    expect(lookOf(tester).$2, BorderSide(color: hue.solid, width: 3));
  });

  testWidgets('a wrong field is red until it is right', (tester) async {
    await pumpField(
      tester,
      AppFieldBox(label: 'Name', controller: text, error: 'Required'),
    );
    final red = palette.onRaised(palette.red);
    expect(lookOf(tester).$1, red.field);
    expect(lookOf(tester).$2, BorderSide(color: palette.bad, width: 2));
    expect(
      tester.widget<Text>(find.text('Required')).style?.color,
      palette.red.ink,
    );

    await pumpField(tester, AppFieldBox(label: 'Name', controller: text));
    expect(lookOf(tester).$1, hue.field);
    expect(find.text('Required'), findsNothing);
  });

  testWidgets('the line below can be found while something is wrong', (
    tester,
  ) async {
    const key = Key('error');
    AppFieldBox field(String? error) => AppFieldBox(
      label: 'Name',
      controller: text,
      note: 'Shown in the list',
      error: error,
      errorKey: key,
    );
    await pumpField(tester, field(null));
    await tester.tap(find.byType(TextField));
    expect(find.byKey(key), findsNothing);

    await pumpField(tester, field('A name is required.'));

    expect(
      find.descendant(
        of: find.byKey(key),
        matching: find.text('A name is required.'),
      ),
      findsOneWidget,
    );
    expect(inputOf(tester).focusNode.hasFocus, isTrue);
  });

  testWidgets('a field that cannot be used is grey and says why', (
    tester,
  ) async {
    await pumpField(
      tester,
      AppFieldBox(
        label: 'Key',
        controller: text,
        enabled: false,
        alert: 'The keychain is locked',
        note: 'Optional',
      ),
    );

    expect(lookOf(tester).$1, isNot(hue.field));
    expect(
      tester.widget<Text>(find.text('The keychain is locked')).style?.color,
      palette.pink.ink,
    );
    expect(find.text('Optional'), findsNothing);

    await tester.tap(find.byType(TextField), warnIfMissed: false);
    await tester.pump();
    expect(inputOf(tester).focusNode.hasFocus, isFalse);
  });

  testWidgets('the pointer makes the box a little darker', (tester) async {
    await pumpField(tester, AppFieldBox(label: 'Name', controller: text));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(find.byType(TextField)));
    await tester.pumpAndSettle();
    expect(
      lookOf(tester).$1.computeLuminance(),
      lessThan(hue.field.computeLuminance()),
    );

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(lookOf(tester).$1, hue.field);
  });

  testWidgets('Enter submits and leaves the focus there', (tester) async {
    String? submitted;
    await pumpField(
      tester,
      AppFieldBox(
        label: 'Name',
        controller: text,
        onSubmitted: (value) => submitted = value,
      ),
    );
    await tester.enterText(find.byType(TextField), 'words');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(submitted, 'words');
    expect(inputOf(tester).focusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('a long text gets more lines and scrolls in them', (
    tester,
  ) async {
    await pumpField(tester, AppFieldBox(label: 'Name', controller: text));
    final one = tester.getSize(box).height;
    await pumpField(
      tester,
      AppFieldBox(label: 'Name', controller: text, lines: 3),
    );
    final three = tester.getSize(box).height;
    expect(three, greaterThan(one + 2 * 20));
    expect(inputOf(tester).keyboardType, TextInputType.multiline);

    text.text = List.filled(9, 'words').join('\n');
    await tester.pumpAndSettle();
    expect(tester.getSize(box).height, three);
  });

  testWidgets('text and example stand exactly below the name', (tester) async {
    for (final (direction, words) in [
      (TextDirection.ltr, 'words'),
      (TextDirection.rtl, 'مرحبا'),
    ]) {
      for (final lines in [1, 3]) {
        // The side at which a line begins.
        double startOf(Rect rect) =>
            direction == TextDirection.ltr ? rect.left : rect.right;
        await pumpField(
          tester,
          AppFieldBox(
            label: 'Name',
            controller: text,
            hint: 'example',
            lines: lines,
          ),
          direction: direction,
        );
        final name = startOf(tester.getRect(find.text('Name')));
        expect(startOf(tester.getRect(find.text('example'))), name);

        text.text = words;
        await tester.pumpAndSettle();
        final line = tester
            .state<EditableTextState>(find.byType(EditableText))
            .renderEditable;
        final typed = line
            .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: words.length),
            )
            .single
            .toRect()
            .shift(line.localToGlobal(Offset.zero));
        expect(startOf(typed), moreOrLessEquals(name, epsilon: 0.01));
        text.clear();
      }
    }
  });

  testWidgets('with an error there is no required word', (tester) async {
    await pumpField(
      tester,
      AppFieldBox(
        label: 'Name',
        controller: text,
        error: 'Wrong name',
        requiredText: 'Required',
      ),
    );

    expect(find.text('Required'), findsNothing);
    expect(find.text('Wrong name'), findsOneWidget);
  });

  testWidgets('without room the name is cut off, not the required word', (
    tester,
  ) async {
    final label = 'A name that is far too long for its box ' * 3;
    await pumpField(
      tester,
      AppFieldBox(label: 'Name', controller: text, requiredText: 'Required'),
    );
    final wordWidth = tester.getSize(find.text('Required')).width;

    await pumpField(
      tester,
      AppFieldBox(label: label, controller: text, requiredText: 'Required'),
    );

    expect(tester.getSize(find.text('Required')).width, wordWidth);
    final name = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(label), matching: find.byType(RichText)),
    );
    expect(name.didExceedMaxLines, isTrue);
    expect(
      tester.getRect(find.text('Required')).left -
          tester.getRect(find.text(label)).right,
      12,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a text runs the way its letters do', (tester) async {
    TextDirection direction() => tester
        .state<EditableTextState>(find.byType(EditableText))
        .renderEditable
        .textDirection;
    await pumpField(tester, AppFieldBox(label: 'Name', controller: text));
    text.text = 'مرحبا';
    await tester.pump();
    expect(direction(), TextDirection.rtl);

    await pumpField(
      tester,
      AppFieldBox(label: 'Name', controller: text),
      direction: TextDirection.rtl,
    );
    text.text = 'https://example.com';
    await tester.pump();
    expect(direction(), TextDirection.ltr);

    text.clear();
    await tester.pump();
    expect(direction(), TextDirection.rtl);
  });
}
