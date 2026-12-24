import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';

import 'control_harness.dart';

const _place = Rect.fromLTWH(400, 0, 300, 40);

void main() {
  testWidgets('a Latin name reads from left to right in an Arabic app', (
    tester,
  ) async {
    await _pump(tester, '@cf/meta/llama-4', const Locale('ar'));

    final letters = _letters(tester);
    expect(letters.first.left, lessThan(letters[1].left));
    expect(letters.last.right, moreOrLessEquals(_place.right, epsilon: 1));
  });

  testWidgets('an Arabic name reads from right to left in an English app', (
    tester,
  ) async {
    await _pump(tester, '- نموذج', const Locale('en'));

    final letters = _letters(tester);
    expect(letters.first.left, greaterThan(letters.last.left));
    expect(letters.last.left, moreOrLessEquals(_place.left, epsilon: 1));
  });

  testWidgets('a long Latin name loses its end in an Arabic app', (
    tester,
  ) async {
    await _pump(
      tester,
      'accounts/fireworks/models/llama-v4-maverick-instruct-basic',
      const Locale('ar'),
    );

    // The dots follow the letters, so they stand on the right.
    expect(_letters(tester).first.left, greaterThan(_place.left));
    expect(
      tester.widget<RichText>(find.byType(RichText)).textDirection,
      TextDirection.ltr,
    );
  });
}

Future<void> _pump(WidgetTester tester, String name, Locale locale) =>
    pumpControl(
      tester,
      Padding(
        padding: EdgeInsets.only(left: _place.left),
        child: SizedBox(
          width: _place.width,
          child: Builder(
            builder: (context) => NameText(
              name,
              maxLines: 1,
              style: AppTextStyles.bodyOf(context),
            ),
          ),
        ),
      ),
      locale: locale,
      alignment: Alignment.topLeft,
    );

/// The places of the letters in the window, in the order they are written.
List<Rect> _letters(WidgetTester tester) {
  final text = tester.renderObject<RenderParagraph>(find.byType(RichText));
  final length = text.text.toPlainText().length;
  return [
    for (var i = 0; i < length; i++)
      for (final box in text.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      ))
        text.localToGlobal(box.toRect().topLeft) & box.toRect().size,
  ];
}
