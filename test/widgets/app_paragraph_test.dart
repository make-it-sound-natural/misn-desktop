import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';

const _style = TextStyle(
  fontFamily: AppFonts.family,
  fontSize: 14,
  height: 1.5,
  color: Colors.black,
);

TextPainter _painterOf(
  String text, {
  TextDirection textDirection = TextDirection.ltr,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: _style),
    textDirection: textDirection,
  );
  addTearDown(painter.dispose);
  return painter;
}

/// Where every line of [painter] starts when it is as full as it can be.
List<int> _fullLines(TextPainter painter, double width) {
  painter.layout(maxWidth: width);
  final starts = <int>[];
  var end = painter.plainText.length;
  while (end > 0) {
    end = painter.getLineBoundary(TextPosition(offset: end - 1)).start;
    starts.insert(0, end);
  }
  return starts;
}

/// The lines of a [text] in this [width], as the paragraph draws them.
List<String> _linesOf(String text, double width) {
  final painter = _painterOf(text);
  final full = _fullLines(painter, width);
  final even = evenBreaks(painter, width);
  final starts = even == null
      ? full
      : [...full.take(full.length - even.length), ...even];
  return [
    for (final (i, start) in starts.indexed)
      text
          .substring(start, i + 1 < starts.length ? starts[i + 1] : text.length)
          .trimRight(),
  ];
}

double _widthOf(String line) => (_painterOf(line)..layout()).width;

void main() {
  const long =
      'Send a screenshot with shortcut rewrites. Rewrites take a little '
      'longer. Screenshots may include sensitive visible content.';

  group('evenBreaks', () {
    test('never leaves a short word alone on the last line', () {
      var changed = 0;
      for (var width = 130.0; width < 700; width += 3) {
        final full = _fullLines(_painterOf(long), width).length;
        final lines = _linesOf(long, width);

        expect(lines, hasLength(full), reason: 'lines in $width');
        expect(lines.join(' '), long, reason: 'text in $width');
        for (final line in lines) {
          expect(_widthOf(line), lessThan(width + 0.1), reason: line);
        }
        final last = lines.last;
        final isAlone = !last.contains(' ') && _widthOf(last) < width / 3;
        expect(isAlone, isFalse, reason: '«$last» in $width');
        if (evenBreaks(_painterOf(long), width) != null) changed++;
      }
      expect(changed, greaterThan(0));
    });

    test('shares the room between the lines before', () {
      const text = 'Installed version, release channel and project links.';

      expect(_linesOf(text, 310), [
        'Installed version, release channel and',
        'project links.',
      ]);
    });

    test('leaves a last line with two words, or with a long one', () {
      expect(evenBreaks(_painterOf('One two three four'), 90), isNull);
      expect(evenBreaks(_painterOf('Please check the certificate'), 140), null);
      expect(evenBreaks(_painterOf('One line'), 200), isNull);
      expect(evenBreaks(_painterOf(''), 200), isNull);
    });

    test('keeps the parts of a word together that a hyphen joins', () {
      const text = 'Ошибка: провайдер отклонил API-ключ';

      final full = _fullLines(_painterOf(text), 250);
      expect(text.substring(full.last), 'ключ');
      expect(_linesOf(text, 250).last, 'API-ключ');
    });

    test('leaves languages without spaces and very long words alone', () {
      const chinese = '更快的模式回答更早，但费用更高。请先检查您的服务提供商的价格。';
      for (var width = 60.0; width < 400; width += 7) {
        expect(evenBreaks(_painterOf(chinese), width), isNull);
        expect(evenBreaks(_painterOf('m' * 60), width), isNull);
      }
    });

    test('works from right to left', () {
      const arabic =
          'يرسل لقطة شاشة مع إعادة الصياغة. قد تحتوي اللقطات على محتوى '
          'حساس مرئي.';
      var changed = 0;
      for (var width = 120.0; width < 500; width += 3) {
        final painter = _painterOf(arabic, textDirection: TextDirection.rtl);
        final even = evenBreaks(painter, width);
        if (even == null) continue;
        changed++;
        expect(arabic.substring(even.last).trim(), contains(' '));
      }
      expect(changed, greaterThan(0));
    });
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    TextDirection textDirection = TextDirection.ltr,
  }) => tester.pumpWidget(
    Directionality(
      textDirection: textDirection,
      child: DefaultTextStyle(
        style: _style,
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  );

  testWidgets('draws the lines that it has found', (tester) async {
    final key = GlobalKey();
    Future<double> widthOfLastLine(Widget text) async {
      await pump(
        tester,
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: Colors.white,
            child: SizedBox(width: 250, child: text),
          ),
        ),
      );
      final box = key.currentContext!.findRenderObject()!;
      final image = (await tester.runAsync(
        (box as RenderRepaintBoundary).toImage,
      ))!;
      addTearDown(image.dispose);
      final pixels = (await tester.runAsync(image.toByteData))!;
      return _inkIn(image, pixels, top: image.height - 21);
    }

    const text = 'Ошибка: провайдер отклонил API-ключ';

    expect(await widthOfLastLine(const Text(text)), closeTo(33, 3));
    expect(await widthOfLastLine(const AppParagraph(text)), closeTo(64, 3));
  });

  testWidgets('is as high as a text with the same number of lines', (
    tester,
  ) async {
    var changed = 0;
    for (var width = 140.0; width < 700; width += 14) {
      if (evenBreaks(_painterOf(long), width) != null) changed++;
      await pump(tester, SizedBox(width: width, child: const Text(long)));
      final size = tester.getSize(find.text(long));

      await pump(
        tester,
        SizedBox(width: width, child: const AppParagraph(long)),
      );
      final box = tester.renderObject<RenderBox>(find.text(long));

      expect(box.size.height, size.height);
      expect(box.getMaxIntrinsicHeight(width), size.height);
      expect(box.getDryLayout(box.constraints), box.size);
    }
    expect(changed, greaterThan(0));
  });

  testWidgets('tests and screen readers find the words', (tester) async {
    const text = 'Read the docs: https://platform.openai.com/docs';
    await pump(tester, const AppParagraph(text));

    expect(find.text(text), findsOneWidget);
    expect(find.textContaining('platform.openai.com'), findsOneWidget);
    expect(tester.getSemantics(find.text(text)).label, text);
  });

  testWidgets('an address does not break behind its scheme', (tester) async {
    const address = 'https://platform.openai.com';
    await pump(tester, const AppParagraph('Read the docs: $address/docs'));
    final box = tester.renderObject<RenderBox>(find.byType(AppParagraph));

    expect(
      box.getMinIntrinsicWidth(double.infinity),
      greaterThanOrEqualTo(_widthOf(address)),
    );
  });

  testWidgets('stands on the same line as the text beside it', (tester) async {
    await pump(
      tester,
      const Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text('Large', style: TextStyle(fontSize: 28)),
          AppParagraph('small'),
          Text('small, too'),
        ],
      ),
    );

    expect(
      tester.getTopLeft(find.text('small')).dy,
      tester.getTopLeft(find.text('small, too')).dy,
    );
    expect(tester.getTopLeft(find.text('small')).dy, greaterThan(5));
  });

  testWidgets('follows its text, its style, and the size of all texts', (
    tester,
  ) async {
    await pump(tester, const AppParagraph('Save'));
    final first = tester.getSize(find.text('Save'));

    await pump(tester, const AppParagraph('Save all of them'));
    expect(
      tester.getSize(find.text('Save all of them')).width,
      greaterThan(first.width),
    );
    expect(
      tester.getSemantics(find.text('Save all of them')).label,
      'Save all of them',
    );

    await pump(
      tester,
      const AppParagraph('Save', style: TextStyle(fontSize: 28)),
    );
    expect(tester.getSize(find.text('Save')).height, 42);

    await pump(
      tester,
      const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: AppParagraph('Save'),
      ),
    );
    expect(tester.getSize(find.text('Save')).height, closeTo(31.5, 1));
  });

  group('a beginning with a look of its own', () {
    const strong = TextStyle(fontWeight: FontWeight.w600);

    testWidgets('is a part of the same text', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: DefaultTextStyle(
            style: _style,
            child: Center(
              child: AppParagraph.led(
                'Granted',
                ' · Reads the text',
                leadStyle: strong,
              ),
            ),
          ),
        ),
      );

      final paragraph = find.text('Granted · Reads the text');
      expect(paragraph, findsOneWidget);
      expect(tester.getSemantics(paragraph).label, 'Granted · Reads the text');
      final painter = TextPainter(
        text: const TextSpan(
          style: _style,
          children: [
            TextSpan(text: 'Granted', style: strong),
            TextSpan(text: ' · Reads the text'),
          ],
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      addTearDown(painter.dispose);
      expect(tester.getSize(paragraph).width, closeTo(painter.width, 0.5));
    });

    test('ends where it did after the lines have been broken anew', () {
      List<String> partsOf(ParagraphText text) => [
        for (final part in text.span.children!) (part as TextSpan).text!,
      ];
      const text = ParagraphText(
        'Not-granted yet · it needs you',
        _style,
        leadEnd: 15,
        leadStyle: strong,
      );

      expect(partsOf(text), ['Not-granted yet', ' · it needs you']);
      expect(partsOf(text.brokenAt([4, 12, 21])), [
        'Not-\ngranted\nyet',
        ' · it\nneeds you',
      ]);
      expect(partsOf(text.brokenAt([18])), [
        'Not-granted yet',
        ' ·\nit needs you',
      ]);
    });
  });
}

/// How far the letters below [top] reach.
double _inkIn(ui.Image image, ByteData pixels, {required int top}) {
  for (var x = image.width - 1; x >= 0; x--) {
    for (var y = top; y < image.height; y++) {
      if (pixels.getUint8((y * image.width + x) * 4) < 128) return x + 1;
    }
  }
  return 0;
}
