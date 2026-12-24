import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';

const _words = Key('words');
const _sign = Key('sign');
const _first = Key('first');
const _second = Key('second');

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required double width,
    List<Widget> trailing = const [
      SizedBox(key: _first, width: 120, height: 30),
    ],
    Widget? leading,
    double? trailingWidth,
    bool isWide = false,
    double wordsHeight = 60,
    double? longestWordsHeight,
    TextDirection textDirection = TextDirection.ltr,
  }) => tester.pumpWidget(
    Directionality(
      textDirection: textDirection,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: AppWrappingRow(
            leading: leading,
            leadingGap: 18,
            words: SizedBox(key: _words, height: wordsHeight),
            minWordsWidth: 200,
            spacing: 32,
            runSpacing: 14,
            trailing: trailing,
            trailingWidth: trailingWidth,
            isWide: isWide,
            longestWords: longestWordsHeight == null
                ? null
                : SizedBox(height: longestWordsHeight),
          ),
        ),
      ),
    ),
  );

  Rect rectOf(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

  testWidgets('a control that fits stands at the end, in the middle', (
    tester,
  ) async {
    await pump(tester, width: 500);

    expect(rectOf(tester, _words), const Rect.fromLTWH(0, 0, 348, 60));
    expect(rectOf(tester, _first), const Rect.fromLTWH(380, 15, 120, 30));
  });

  testWidgets('a control that leaves the words too little room stands below', (
    tester,
  ) async {
    await pump(tester, width: 352);
    expect(rectOf(tester, _first).topLeft, const Offset(232, 15));

    await pump(tester, width: 351);
    expect(rectOf(tester, _words), const Rect.fromLTWH(0, 0, 351, 60));
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 74, 120, 30));
    expect(tester.getSize(find.byType(AppWrappingRow)).height, 104);
  });

  testWidgets('a wide control fills a line of its own', (tester) async {
    await pump(tester, width: 500, isWide: true);

    expect(rectOf(tester, _words), const Rect.fromLTWH(0, 0, 500, 60));
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 74, 500, 30));
  });

  testWidgets('a given width counts beside the words only', (tester) async {
    await pump(tester, width: 500, trailingWidth: 250);
    expect(rectOf(tester, _first), const Rect.fromLTWH(250, 15, 250, 30));

    await pump(tester, width: 480, trailingWidth: 250);
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 74, 480, 30));
  });

  testWidgets('a part before the words keeps its place', (tester) async {
    const sign = SizedBox(key: _sign, width: 48, height: 48);
    await pump(tester, width: 500, leading: sign);
    expect(rectOf(tester, _sign), const Rect.fromLTWH(0, 6, 48, 48));
    expect(rectOf(tester, _words), const Rect.fromLTWH(66, 0, 282, 60));
    expect(rectOf(tester, _first), const Rect.fromLTWH(380, 15, 120, 30));

    await pump(tester, width: 400, leading: sign);
    expect(rectOf(tester, _words), const Rect.fromLTWH(66, 0, 334, 60));
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 74, 120, 30));
  });

  testWidgets('room for longer words does not move the parts beside them', (
    tester,
  ) async {
    const sign = SizedBox(key: _sign, width: 48, height: 48);
    for (final (longest, height) in [(60.0, 60.0), (100.0, 100.0)]) {
      await pump(
        tester,
        width: 500,
        leading: sign,
        longestWordsHeight: longest,
      );

      expect(rectOf(tester, _sign), const Rect.fromLTWH(0, 6, 48, 48));
      expect(rectOf(tester, _words), const Rect.fromLTWH(66, 0, 282, 60));
      expect(rectOf(tester, _first), const Rect.fromLTWH(380, 15, 120, 30));
      expect(tester.getSize(find.byType(AppWrappingRow)).height, height);
    }
  });

  testWidgets('longer words use the room below short ones first', (
    tester,
  ) async {
    const sign = SizedBox(key: _sign, width: 48, height: 48);
    for (final (longest, height) in [
      (30.0, 48.0),
      (34.0, 48.0),
      (50.0, 64.0),
    ]) {
      await pump(
        tester,
        width: 500,
        leading: sign,
        wordsHeight: 20,
        longestWordsHeight: longest,
      );

      expect(rectOf(tester, _words).top, 14);
      expect(tester.getSize(find.byType(AppWrappingRow)).height, height);
    }
  });

  testWidgets('a control stands below the room for longer words', (
    tester,
  ) async {
    await pump(tester, width: 351, longestWordsHeight: 100);

    expect(rectOf(tester, _words), const Rect.fromLTWH(0, 0, 351, 60));
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 114, 120, 30));
  });

  testWidgets('controls go below one after the other', (tester) async {
    const trailing = [
      SizedBox(key: _first, width: 120, height: 30),
      SizedBox(key: _second, width: 100, height: 40),
    ];
    await pump(tester, width: 600, trailing: trailing);
    expect(rectOf(tester, _words).width, 316);
    expect(rectOf(tester, _first).left, 348);
    expect(rectOf(tester, _second), const Rect.fromLTWH(500, 10, 100, 40));

    await pump(tester, width: 400, trailing: trailing);
    expect(rectOf(tester, _first), const Rect.fromLTWH(280, 15, 120, 30));
    expect(rectOf(tester, _second), const Rect.fromLTWH(0, 74, 100, 40));

    await pump(tester, width: 300, trailing: trailing);
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 79, 120, 30));
    expect(rectOf(tester, _second), const Rect.fromLTWH(152, 74, 100, 40));

    await pump(tester, width: 240, trailing: trailing);
    expect(rectOf(tester, _first), const Rect.fromLTWH(0, 74, 120, 30));
    expect(rectOf(tester, _second), const Rect.fromLTWH(0, 118, 100, 40));
  });

  testWidgets('starts at the right in a language from right to left', (
    tester,
  ) async {
    await pump(
      tester,
      width: 500,
      leading: const SizedBox(key: _sign, width: 48, height: 48),
      textDirection: TextDirection.rtl,
    );

    expect(rectOf(tester, _sign).right, 500);
    expect(rectOf(tester, _words), const Rect.fromLTWH(152, 0, 282, 60));
    expect(rectOf(tester, _first).left, 0);

    await pump(tester, width: 351, textDirection: TextDirection.rtl);
    expect(rectOf(tester, _first).topRight, const Offset(351, 74));
  });

  testWidgets('says beforehand how large it will be', (tester) async {
    for (final width in [240.0, 300.0, 400.0, 600.0]) {
      for (final isWide in [false, true]) {
        await pump(
          tester,
          width: width,
          isWide: isWide,
          longestWordsHeight: 100,
        );
        final row = tester.renderObject<RenderBox>(find.byType(AppWrappingRow));

        expect(row.getDryLayout(row.constraints), row.size);
        expect(row.getMaxIntrinsicHeight(width), row.size.height);
      }
    }
  });

  testWidgets('is as wide as its parts where the room has no end', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: UnconstrainedBox(
          child: AppWrappingRow(
            words: const SizedBox(key: _words, width: 90, height: 20),
            minWordsWidth: 200,
            spacing: 32,
            runSpacing: 14,
            trailing: const [SizedBox(key: _first, width: 120, height: 30)],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(AppWrappingRow)), const Size(242, 30));
  });

  testWidgets('a click reaches the control and the words', (tester) async {
    final taps = <String>[];
    Widget button(String name) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => taps.add(name),
      child: const SizedBox(width: 120, height: 30),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            child: AppWrappingRow(
              words: button('words'),
              minWordsWidth: 200,
              spacing: 32,
              runSpacing: 14,
              trailing: [button('control')],
            ),
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(20, 15));
    await tester.tapAt(const Offset(20, 60));

    expect(taps, ['words', 'control']);
  });
}
