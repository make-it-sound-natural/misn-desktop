import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/corrected_text.dart';
import 'package:make_it_sound_natural/widgets/correction_marks.dart';

const _source = 'I have made the changes what you asked.';
const _rewrite = 'I made the changes you asked for.';

const double _fontSize = 20;

Future<void> _pump(
  WidgetTester tester, {
  String source = _source,
  String rewrite = _rewrite,
  double width = 700,
  double height = 300,
  bool hasLessMotion = false,
  String? note,
  AppScrollController? controller,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(menuFontSize: 14),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: hasLessMotion),
      child: child!,
    ),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          height: height,
          child: Builder(
            builder: (context) => CorrectedText(
              corrections: TextCorrections.between(source, rewrite),
              style: AppTextStyles.bodyOf(
                context,
              ).copyWith(fontSize: _fontSize, height: 1.75),
              hue: AppPalette.light.blue,
              note: note,
              controller: controller,
            ),
          ),
        ),
      ),
    ),
  ),
);

String? _copied;

void main() {
  setUp(() {
    _copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            _copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pressWithCommand(
    WidgetTester tester,
    LogicalKeyboardKey key,
  ) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
  }

  /// Selects with the mouse from one corner of the text to the other.
  Future<void> dragOver(WidgetTester tester) async {
    final text = find.byType(RichText).first;
    final gesture = await tester.startGesture(
      tester.getTopLeft(text) + const Offset(1, 4),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(tester.getBottomRight(text) - const Offset(1, 4));
    await tester.pump();
    await gesture.up();
    await tester.pump();
  }

  testWidgets('shows the removed words beside the new ones', (tester) async {
    await _pump(tester);

    final shown = tester
        .widget<RichText>(find.byType(RichText).first)
        .text
        .toPlainText(includeSemanticsLabels: false);
    expect(shown, contains('have'));
    expect(shown, contains('for'));
  });

  testWidgets(
    'copies the rewritten text without the removed words',
    (tester) async {
      await _pump(tester);

      await dragOver(tester);
      await pressWithCommand(tester, LogicalKeyboardKey.keyC);

      expect(_copied, _rewrite);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('VoiceOver reads the rewritten text', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);

    expect(find.bySemanticsLabel(_rewrite), findsOneWidget);

    await _pump(tester, note: 'Two words less');
    expect(find.bySemanticsLabel(_rewrite), findsOneWidget);
    expect(find.bySemanticsLabel('Two words less'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('strikes out the removed words and nothing else', (tester) async {
    // A narrower window moves the words to other lines.
    for (final width in [700.0, 150.0]) {
      await _pump(tester, width: width);
      await tester.pumpAndSettle();

      final strokes = _painted(tester).strokes;
      expect(strokes, hasLength(2));
      for (final (index, word) in ['have', 'what'].indexed) {
        final place = _placeOf(tester, word);
        final stroke = strokes[index].place;
        expect(stroke.left, moreOrLessEquals(place.left - 1.5, epsilon: 0.2));
        expect(stroke.right, moreOrLessEquals(place.right + 1.5, epsilon: 0.2));
        // Through the small letters: they reach from the middle of the line
        // half the way to its lower end.
        expect(stroke.top, greaterThan(place.center.dy - 2));
        expect(stroke.bottom, lessThan(place.center.dy + 5));
      }
    }
  });

  testWidgets('puts a round field behind an added word', (tester) async {
    await _pump(tester);

    final field = _painted(tester).fields.single;
    final word = _placeOf(tester, 'for');
    expect(field.left, moreOrLessEquals(word.left - 0.2 * _fontSize));
    expect(field.right, moreOrLessEquals(word.right + 0.2 * _fontSize));
    expect(field.center.dy, moreOrLessEquals(word.center.dy, epsilon: 0.5));
    // Letters of this size are 24 px high.
    expect(field.height, moreOrLessEquals(24 + 0.16 * _fontSize));
    expect(field.tlRadiusX, 0.35 * _fontSize);
    // The field stays clear of the words beside it.
    expect(field.left, greaterThan(_placeOf(tester, 'asked').right));
    expect(field.right, lessThan(_placeOf(tester, '.').left + 0.2 * _fontSize));
  });

  testWidgets('marks each line of words that need two', (tester) async {
    await _pump(
      tester,
      source: 'We ship it as soon as all of us are really ready for that day.',
      rewrite: 'We ship it on Thursday or a bit later in the week that day.',
      width: 330,
    );
    await tester.pumpAndSettle();

    final (:fields, :strokes, selected: _) = _painted(tester);
    expect(fields, hasLength(2));
    expect(
      fields[1].top - fields[0].top,
      moreOrLessEquals(1.75 * _fontSize),
    );
    expect(fields[1].left, moreOrLessEquals(-0.2 * _fontSize));
    expect(fields[0].blRadiusX, fields[1].trRadiusX);
    expect(strokes, hasLength(2));
    expect(strokes[1].place.top, greaterThan(strokes[0].place.bottom + 20));
    expect(strokes[1].place.left, moreOrLessEquals(-1.5, epsilon: 0.2));
  });

  testWidgets('ends a mark with the last word of a line', (tester) async {
    // However many spaces follow it there, and wherever the end is.
    for (final (short, long, last, isRtl) in const [
      (
        'We ship it that day.',
        'We ship it on Thursday or a  bit   later in the week that day.',
        'bit',
        false,
      ),
      (
        'אני רוצה היום אם אפשר',
        'אני רוצה לחכות עד  שכל הבדיקות   יעברו בהצלחה היום אם אפשר',
        'הבדיקות',
        true,
      ),
    ]) {
      double endOf(Rect place) => isRtl ? -place.left : place.right;

      await _pump(tester, source: short, rewrite: long, width: 300);
      final field = _painted(tester).fields.first.outerRect;
      expect(
        endOf(field) - endOf(_placeOf(tester, last)),
        moreOrLessEquals(0.2 * _fontSize),
      );

      await _pump(tester, source: long, rewrite: short, width: 300);
      await tester.pumpAndSettle();
      final stroke = _painted(tester).strokes.first.place;
      expect(
        endOf(stroke) - endOf(_placeOf(tester, last)),
        moreOrLessEquals(1.5, epsilon: 0.2),
      );
    }
  });

  testWidgets('keeps a mark off the letter right beside it', (tester) async {
    for (final (source, rewrite, added, removed, isRtl) in const [
      ('Also I am done, now', 'Also, I am done now', 'Also', 'done', false),
      ('אני חושב שזה שלי, תודה', 'אני חושב, שזה שלי תודה', 'חושב', 'שלי', true),
      // From the right, but the letter beside the comma is the first one.
      ('ראיתי את ה API היום', 'ראיתי את ה API, היום', 'API', null, true),
    ]) {
      await _pump(tester, source: source, rewrite: rewrite);
      await tester.pumpAndSettle();
      final (:fields, :strokes, selected: _) = _painted(tester);
      double gapAfter(String word, Rect mark) {
        final place = _placeOf(tester, word);
        return isRtl ? place.left - mark.right : mark.left - place.right;
      }

      final field = fields.single.outerRect;
      expect(gapAfter(added, field), moreOrLessEquals(0, epsilon: 0.01));
      expect(
        field.center.dx,
        moreOrLessEquals(_placeOf(tester, ',').center.dx, epsilon: 0.01),
      );
      if (removed == null) continue;
      final stroke = strokes.single.place;
      expect(gapAfter(removed, stroke), inExclusiveRange(0, 0.7));
    }
  });

  testWidgets('strikes Arabic words above the joins of the letters', (
    tester,
  ) async {
    Future<double> heightOfStroke(String source, String rewrite) async {
      await _pump(tester, source: source, rewrite: rewrite);
      await tester.pumpAndSettle();
      return _painted(tester).strokes.single.place.center.dy;
    }

    final latin = await heightOfStroke('We all agree now', 'We agree now');
    final arabic = await heightOfStroke(
      'أرى أن نؤجل هذا الإصدار إلى يوم الخميس',
      'أرى أن نؤجل الإصدار إلى يوم الخميس',
    );

    expect(latin - arabic, moreOrLessEquals(0.07 * _fontSize, epsilon: 0.8));
  });

  testWidgets('reads from the right when the text does', (tester) async {
    await _pump(
      tester,
      source: 'أرى أن نؤجل هذا الإصدار إلى يوم الخميس',
      rewrite: 'أرى أن نؤجل الإصدار إلى يوم الخميس',
    );
    expect(_placeOf(tester, 'أرى').right, moreOrLessEquals(700, epsilon: 1));

    await tester.pump(const Duration(milliseconds: 280));
    final (:place, :share, :start) = _painted(tester).strokes.single;
    expect(share, inExclusiveRange(0, 1));
    expect(start, moreOrLessEquals(place.right, epsilon: 0.2));
  });

  testWidgets('draws one stroke after the other', (tester) async {
    await _pump(
      tester,
      source: 'We all agree with this very good plan of yours now.',
      rewrite: 'We agree with this good plan now.',
    );
    List<double> drawn() => [
      for (final stroke in _painted(tester).strokes) stroke.share,
    ];

    await tester.pump(const Duration(milliseconds: 230));
    expect(drawn(), isEmpty, reason: 'the text comes first');

    await tester.pump(const Duration(milliseconds: 70));
    expect(drawn(), [inExclusiveRange(0, 1)]);

    await tester.pump(const Duration(milliseconds: 60));
    expect(drawn(), [inExclusiveRange(0, 1), inExclusiveRange(0, 1)]);
    expect(drawn().first, greaterThan(drawn().last));

    await tester.pump(const Duration(milliseconds: 100));
    expect(drawn(), [1, inExclusiveRange(0, 1), inExclusiveRange(0, 1)]);

    await tester.pump(const Duration(milliseconds: 240));
    expect(drawn(), [1, 1, 1]);
    expect(await tester.pumpAndSettle(), 1);
  });

  testWidgets('draws the strokes again only for other corrections', (
    tester,
  ) async {
    await _pump(tester);
    await tester.pumpAndSettle();

    await _pump(tester);
    expect(_painted(tester).strokes, hasLength(2));

    await _pump(tester, rewrite: 'I made the changes you asked.');
    expect(_painted(tester).strokes, isEmpty);
    await tester.pumpAndSettle();
    expect(_painted(tester).strokes, hasLength(2));
  });

  testWidgets('shows all strokes at once when motion is reduced', (
    tester,
  ) async {
    await _pump(tester, hasLessMotion: true);

    expect(
      [
        for (final stroke in _painted(tester).strokes) stroke.share,
      ],
      [1, 1],
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('highlights the selection without the removed words', (
    tester,
  ) async {
    await _pump(tester);

    await dragOver(tester);

    final selected = _painted(tester).selected;
    expect(selected, hasLength(3));
    // As high as the line, so that the lines of a long selection touch.
    expect({for (final place in selected) place.height}, {1.75 * _fontSize});
    expect(selected[0].right, _placeOf(tester, 'have').left);
    expect(selected[1].left, _placeOf(tester, 'made').left);
    expect(selected[1].right, _placeOf(tester, 'what').left);
    expect(selected[2].left, _placeOf(tester, 'you').left);
    expect(selected[2].right, greaterThan(_placeOf(tester, 'for').right));
  });

  testWidgets(
    'keeps the selection for "Copy" in its menu and drops it elsewhere',
    (tester) async {
      // While another app is in front, a selection stays as it is.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _pump(tester);
      await dragOver(tester);

      await tester.tapAt(
        _placeOf(tester, 'asked').center,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(_copied, _rewrite);

      await dragOver(tester);
      expect(_painted(tester).selected, isNotEmpty);
      await tester.tapAt(
        const Offset(750, 550),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(_painted(tester).selected, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'shows a note that is not copied with the text',
    (tester) async {
      const rewrite = 'Your changes are done.';
      await _pump(tester, rewrite: rewrite, note: 'Hardly a word was kept');
      expect(find.text('Hardly a word was kept'), findsOneWidget);
      expect(_painted(tester).fields, isEmpty);

      await tester.tap(
        find.byType(CorrectionMarks),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await pressWithCommand(tester, LogicalKeyboardKey.keyA);
      await pressWithCommand(tester, LogicalKeyboardKey.keyC);

      expect(_copied, rewrite);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('scrolls a text that does not fit', (tester) async {
    final controller = AppScrollController();
    addTearDown(controller.dispose);
    await _pump(tester, width: 160, height: 90, controller: controller);

    await tester.scrollUntilVisible(
      find.byType(CorrectionMarks),
      40,
      scrollable: find.byType(Scrollable),
    );
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('is no stop for Tab', (tester) async {
    await _pump(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final focused = FocusManager.instance.primaryFocus?.context;
    expect(
      focused?.findAncestorWidgetOfExactType<CorrectedText>(),
      isNull,
    );
  });
}

RenderParagraph _paragraphIn(WidgetTester tester) => tester.renderObject(
  find.descendant(
    of: find.byType(CorrectionMarks),
    matching: find.byType(RichText),
  ),
);

/// Where [word] stands in the text, as high as its line.
Rect _placeOf(WidgetTester tester, String word) {
  final paragraph = _paragraphIn(tester);
  final start = paragraph.text
      .toPlainText(includeSemanticsLabels: false)
      .indexOf(word);
  return paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + word.length),
      )
      .map((box) => box.toRect())
      .reduce((all, box) => all.expandToInclude(box));
}

typedef _Stroke = ({Rect place, double share, double start});

/// The marks around the words, in the order in which they are painted.
({List<RRect> fields, List<Rect> selected, List<_Stroke> strokes}) _painted(
  WidgetTester tester,
) {
  final canvas = TestRecordingCanvas();
  tester
      .renderObject(find.byType(CorrectionMarks))
      .paint(TestRecordingPaintingContext(canvas), Offset.zero);
  final fields = <RRect>[];
  final selected = <Rect>[];
  final strokes = <_Stroke>[];
  final calls = [for (final call in canvas.invocations) call.invocation];
  for (final (index, call) in calls.indexed) {
    switch (call.memberName) {
      case #drawRRect:
        fields.add(call.positionalArguments.first as RRect);
      case #drawRect:
        final [place as Rect, paint as Paint] = call.positionalArguments;
        // The text paints its own selection too, but nobody can see that.
        if (paint.color.a > 0) selected.add(place);
      case #scale:
        // A stroke grows from the place to which the canvas was moved before.
        final start = calls[index - 1].positionalArguments.first as double;
        final path = calls[index + 2].positionalArguments.first as Path;
        strokes.add((
          place: path.getBounds(),
          share: call.positionalArguments.first as double,
          start: start,
        ));
    }
  }
  return (fields: fields, selected: selected, strokes: strokes);
}
