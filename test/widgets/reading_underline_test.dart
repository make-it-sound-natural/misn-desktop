import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/reading_underline.dart';

const _fontSize = 20.0;
const double _lineHeight = 1.5 * _fontSize;
const _padding = EdgeInsets.fromLTRB(5, 4, 12, 6);

const _threeLines = 'aaaaaaaaaa\nbbbbbbbbbb\ncccccccccc';

/// A stroke as it is painted, seen from the corner of the widget.
typedef _Stroke = ({
  Rect place,
  double start,
  double share,
  Color color,
  double opacity,
});

class _Fixture {
  _Fixture(this.tester, {String text = _threeLines})
    : text = TextEditingController(text: text) {
    addTearDown(this.text.dispose);
    addTearDown(scroll.dispose);
    addTearDown(focus.dispose);
  }

  final WidgetTester tester;
  final TextEditingController text;
  final ScrollController scroll = ScrollController();
  final FocusNode focus = FocusNode();

  Future<void> pump({
    bool isRunning = true,
    bool hasLessMotion = false,
    Size size = const Size(400, 300),
    TextDirection direction = TextDirection.ltr,
  }) async {
    const style = TextStyle(
      fontSize: _fontSize,
      height: 1.5,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: hasLessMotion),
          child: child!,
        ),
        home: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: size,
              child: ReadingUnderline(
                isRunning: isRunning,
                text: text,
                scroll: scroll,
                style: style,
                padding: _padding,
                child: TextField(
                  controller: text,
                  scrollController: scroll,
                  focusNode: focus,
                  style: style,
                  textDirection: direction,
                  expands: true,
                  maxLines: null,
                  decoration: const InputDecoration(contentPadding: _padding),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> wait(int milliseconds) =>
      tester.pump(Duration(milliseconds: milliseconds));

  /// What the pen has drawn, from the first line to the last one.
  List<_Stroke> get strokes {
    final pen = find.descendant(
      of: find.byType(AnimatedSwitcher),
      matching: find.byType(CustomPaint),
    );
    if (pen.evaluate().isEmpty) return const [];
    final canvas = TestRecordingCanvas();
    tester
        .renderObject<RenderCustomPaint>(pen)
        .paint(TestRecordingPaintingContext(canvas), Offset.zero);
    final calls = [for (final call in canvas.invocations) call.invocation];
    Offset movedBy(Invocation call) => Offset(
      call.positionalArguments[0] as double,
      call.positionalArguments[1] as double,
    );
    var origin = Offset.zero;
    final strokes = <_Stroke>[];
    for (final (index, call) in calls.indexed) {
      switch (call.memberName) {
        case #clipRect:
          origin = movedBy(calls[index - 1]);
        case #drawPath:
          final [path as Path, paint as Paint] = call.positionalArguments;
          strokes.add((
            place: path.getBounds().shift(origin),
            start: movedBy(calls[index - 3]).dx + origin.dx,
            share: calls[index - 2].positionalArguments.first as double,
            color: paint.color.withValues(alpha: 1),
            opacity: paint.color.a,
          ));
      }
    }
    return strokes..sort((a, b) => a.place.top.compareTo(b.place.top));
  }

  /// The lines under which there is a stroke, without a scrolled field.
  List<int> get lines => [
    for (final stroke in strokes)
      (stroke.place.center.dy - _padding.top) ~/ _lineHeight,
  ];
}

Matcher _isNear(double value) => moreOrLessEquals(value, epsilon: 0.02);

void main() {
  testWidgets('underlines one line after the other', (tester) async {
    const palette = AppPalette.light;
    final fixture = _Fixture(tester);
    await fixture.pump(isRunning: false);
    expect(fixture.strokes, isEmpty);

    // The pen begins at once.
    await fixture.pump();
    await fixture.wait(224);
    expect(fixture.lines, [0]);
    expect(fixture.strokes.single.share, _isNear(0.5));
    expect(fixture.strokes.single.opacity, 1);
    expect(fixture.strokes.single.color, isSameColorAs(palette.blue.line));

    await fixture.wait(300);
    final [first, second] = fixture.strokes;
    expect(fixture.lines, [0, 1]);
    expect(first.share, 1);
    expect(first.opacity, _isNear(0.89));
    expect(second.share, _isNear(0.19));
    expect(second.color, isSameColorAs(palette.orange.line));

    await fixture.wait(440);
    expect(fixture.lines, [0, 1, 2]);
    expect(fixture.strokes.first.opacity, _isNear(0.31));
    expect(fixture.strokes.last.color, isSameColorAs(palette.purple.line));

    // A stroke is gone after one and a half seconds.
    await fixture.wait(540);
    expect(fixture.lines, [1, 2]);
  });

  testWidgets('starts again after a short pause', (tester) async {
    final fixture = _Fixture(tester);
    await fixture.pump();
    await fixture.wait(0);

    await fixture.wait(3 * 440 + 100);
    expect(fixture.lines, [0, 1, 2]);
    expect(fixture.strokes.first.share, 1);
    await fixture.wait(440);
    expect(fixture.lines, [0, 1, 2]);
    expect(fixture.strokes.first.share, _isNear(0.22));
  });

  testWidgets('does not hurry over a short text', (tester) async {
    final fixture = _Fixture(tester, text: 'aaaaaaaaaa');
    await fixture.pump();
    await fixture.wait(0);

    await fixture.wait(4 * 440 - 100);
    expect(fixture.strokes, isEmpty);
    await fixture.wait(200);
    expect(fixture.lines, [0]);
  });

  testWidgets('leaves out empty lines', (tester) async {
    final fixture = _Fixture(tester, text: 'aa\n\n\nbb\n');
    await fixture.pump(hasLessMotion: true);

    expect(fixture.lines, [0, 3]);
  });

  testWidgets('underlines a line from its first letter to its last one', (
    tester,
  ) async {
    final fixture = _Fixture(tester, text: 'one\ntwo three four');
    await fixture.pump(hasLessMotion: true);

    final field = tester
        .state<EditableTextState>(find.byType(EditableText))
        .renderEditable;
    final strokes = fixture.strokes;
    expect(strokes, hasLength(2));
    for (final (index, end) in [3, 18].indexed) {
      final stroke = strokes[index];
      final cursor = field.getLocalRectForCaret(TextPosition(offset: end));
      expect(stroke.start, _padding.left);
      expect(stroke.place.left, closeTo(stroke.start, 0.1));
      expect(stroke.place.right, closeTo(_padding.left + cursor.left, 1));
      // It lies between the letters and the next line.
      final line = _padding.top + index * _lineHeight;
      expect(stroke.place.top, greaterThan(line + 0.7 * _lineHeight));
      expect(stroke.place.bottom, lessThan(line + 1.1 * _lineHeight));
    }
  });

  testWidgets('reads Arabic from the right', (tester) async {
    final fixture = _Fixture(tester, text: 'مرحبا');
    await fixture.pump(direction: TextDirection.rtl);
    await fixture.wait(0);
    await fixture.wait(100);

    final stroke = fixture.strokes.single;
    expect(stroke.start, closeTo(stroke.place.right, 0.1));
    // The field keeps three pixels free for its cursor.
    expect(stroke.start, 400 - _padding.right - 3);
  });

  testWidgets('reads what can be seen and follows the field', (tester) async {
    final fixture = _Fixture(tester, text: List.filled(40, 'aaa').join('\n'));
    // Three lines and a third of the fourth one.
    await fixture.pump(size: const Size(400, 110));
    await fixture.wait(0);
    await fixture.wait(3 * 440 + 100);
    expect(fixture.lines, [0, 1, 2]);

    fixture.scroll.jumpTo(10);
    await fixture.wait(0);
    // The strokes that are there already move with their lines.
    final before = fixture.strokes;
    fixture.scroll.jumpTo(17 * _lineHeight);
    await tester.pump();
    expect(fixture.strokes, isEmpty);
    fixture.scroll.jumpTo(20);
    await tester.pump();
    expect(
      fixture.strokes.last.place.top,
      _isNear(before.last.place.top - 10),
    );

    // The next one is drawn under the first line that can be seen now.
    fixture.scroll.jumpTo(17 * _lineHeight);
    await fixture.wait(440);
    expect(fixture.lines, [0]);
    expect(fixture.strokes.single.share, _isNear(0.22));
  });

  testWidgets('begins anew with another text', (tester) async {
    final fixture = _Fixture(tester);
    await fixture.pump();
    await fixture.wait(0);
    await fixture.wait(600);
    expect(fixture.lines, [0, 1]);

    fixture.text.text = 'dddddddddd\neeeeeeeeee';
    await fixture.wait(0);
    await fixture.wait(16);
    await fixture.wait(100);
    expect(fixture.strokes.first.share, _isNear(0.22));
  });

  testWidgets('fades when the work is done', (tester) async {
    final fixture = _Fixture(tester);
    await fixture.pump();
    await fixture.wait(0);
    await fixture.wait(300);
    double opacity() => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(AnimatedSwitcher),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    expect(opacity(), 1);

    await fixture.pump(isRunning: false);
    await fixture.wait(0);
    await fixture.wait(80);
    expect(opacity(), allOf(greaterThan(0), lessThan(0.5)));

    // After that nothing moves any more.
    await tester.pumpAndSettle();
    expect(fixture.strokes, isEmpty);
  });

  testWidgets('two runs may end shortly after each other', (tester) async {
    final fixture = _Fixture(tester);
    for (var run = 0; run < 3; run++) {
      await fixture.pump();
      await fixture.wait(20);
      await fixture.pump(isRunning: false);
      await fixture.wait(20);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(fixture.strokes, isEmpty);
  });

  testWidgets('shows quiet lines with less motion', (tester) async {
    final fixture = _Fixture(tester);
    await fixture.pump(hasLessMotion: true);
    // Nothing moves, although the work goes on.
    await tester.pumpAndSettle();

    expect(fixture.lines, [0, 1, 2]);
    for (final stroke in fixture.strokes) {
      expect(stroke.share, 1);
      expect(stroke.opacity, _isNear(0.5));
    }

    fixture.text.text = 'aaaaaaaaaa';
    await tester.pump();
    expect(fixture.lines, [0]);

    await fixture.pump(isRunning: false, hasLessMotion: true);
    expect(fixture.strokes, isEmpty);
  });

  testWidgets('does not get in the way of the field', (tester) async {
    final fixture = _Fixture(tester);
    await fixture.pump(isRunning: false);
    final field = tester.state(find.byType(EditableText));
    final size = tester.getSize(find.byType(TextField));

    await fixture.pump();
    await tester.tapAt(const Offset(100, 20));
    await fixture.wait(100);

    expect(fixture.focus.hasFocus, isTrue);
    expect(tester.state(find.byType(EditableText)), same(field));
    expect(tester.getSize(find.byType(TextField)), size);
    await tester.enterText(find.byType(TextField), '');
    await fixture.wait(500);
    expect(fixture.strokes, isEmpty);

    await fixture.pump(isRunning: false);
    await fixture.wait(200);
    expect(tester.state(find.byType(EditableText)), same(field));
    expect(fixture.focus.hasFocus, isTrue);
  });

  testWidgets('stops when less motion is asked for later', (tester) async {
    final fixture = _Fixture(tester);
    await fixture.pump();
    await fixture.wait(1000);
    expect(tester.hasRunningAnimations, isTrue);

    await fixture.pump(hasLessMotion: true);
    // The theme has a short movement of its own.
    await fixture.wait(1000);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
