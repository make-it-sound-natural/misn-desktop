import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/widgets/app_balanced.dart';

void main() {
  const long =
      'Select text in any app and press the shortcut to rewrite it. The style '
      'you picked lands at your cursor. The alternatives wait here.';

  Future<Size> pump(
    WidgetTester tester,
    String text, {
    required double width,
    bool isBalanced = true,
    AlignmentGeometry alignment = AlignmentDirectional.topStart,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: textDirection,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: AppFonts.family, fontSize: 14),
              child: isBalanced
                  ? AppBalanced(alignment: alignment, child: Text(text))
                  : Align(alignment: Alignment.topLeft, child: Text(text)),
            ),
          ),
        ),
      ),
    );
    return tester.getSize(find.text(text));
  }

  testWidgets('needs no more lines and has the narrowest ones', (tester) async {
    for (final width in [300.0, 420.0, 555.0, 700.0]) {
      final usual = await pump(tester, long, width: width, isBalanced: false);
      final even = await pump(tester, long, width: width);
      expect(even.height, usual.height, reason: 'lines in $width');
      expect(even.width, lessThanOrEqualTo(usual.width));

      final narrower = await pump(
        tester,
        long,
        width: even.width - 2,
        isBalanced: false,
      );
      expect(narrower.height, greaterThan(usual.height));
    }
  });

  testWidgets('leaves a text in one line alone', (tester) async {
    final usual = await pump(tester, 'Hello', width: 300, isBalanced: false);
    final even = await pump(tester, 'Hello', width: 300);

    expect(even.height, usual.height);
    expect(even.width, closeTo(usual.width, 1));
  });

  testWidgets('does not take a taller line for one line more', (tester) async {
    // At first both boxes stand in the first line, which is taller than the
    // second. Then every line has one, so the text gets a little higher.
    const box = WidgetSpan(child: SizedBox(width: 30, height: 20));
    const words = Text.rich(
      TextSpan(
        children: [
          box,
          TextSpan(text: ' one two three four five six seven '),
          box,
          TextSpan(text: ' eight'),
        ],
      ),
    );
    Future<Size> sizeIn(double width, {required bool isBalanced}) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: DefaultTextStyle(
                style: const TextStyle(
                  fontFamily: AppFonts.family,
                  fontSize: 14,
                ),
                child: isBalanced
                    ? const AppBalanced(child: words)
                    : const Align(alignment: Alignment.topLeft, child: words),
              ),
            ),
          ),
        ),
      );
      return tester.getSize(find.byType(RichText));
    }

    final usual = await sizeIn(310, isBalanced: false);
    expect(usual.height, 20 + 17);
    final even = await sizeIn(310, isBalanced: true);
    expect(even.height, 20 + 20);
    expect(even.width, lessThan(usual.width * 0.7));

    final around = tester.renderObject<RenderBox>(find.byType(AppBalanced));
    expect(around.size, Size(310, even.height));
    expect(around.getDryLayout(around.constraints), around.size);
  });

  testWidgets('puts the lines where they are wanted', (tester) async {
    await pump(tester, long, width: 555);
    expect(tester.getTopLeft(find.text(long)), Offset.zero);

    await pump(tester, long, width: 555, textDirection: TextDirection.rtl);
    expect(tester.getTopRight(find.text(long)), const Offset(555, 0));

    await pump(tester, long, width: 555, alignment: Alignment.topCenter);
    expect(tester.getRect(find.text(long)).center.dx, closeTo(277.5, 0.5));
  });

  testWidgets('says beforehand how large it will be', (tester) async {
    for (final width in [300.0, 555.0]) {
      await pump(tester, long, width: width);
      final box = tester.renderObject<RenderBox>(find.byType(AppBalanced));

      expect(box.getDryLayout(box.constraints), box.size);
      expect(box.getMaxIntrinsicHeight(width), box.size.height);
    }
  });
}
