import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';

void main() {
  test('follows most of the words', () {
    expect(readingDirectionOf('Hi! How are you?'), TextDirection.ltr);
    expect(readingDirectionOf('Hi, مرحبًا, how are you?'), TextDirection.ltr);
    expect(readingDirectionOf('مرحبًا يا فريق'), TextDirection.rtl);
    expect(readingDirectionOf('GitHub: مرحبًا يا فريق'), TextDirection.rtl);
  });

  test('is from the left without words', () {
    expect(readingDirectionOf(''), TextDirection.ltr);
    expect(readingDirectionOf('12.'), TextDirection.ltr);
  });

  test('a Latin name keeps its signs in a right-to-left line', () {
    const name = '@cf/llama!';
    const words = ' بمتوسط ثانية';

    /// The [name] as the signs stand from left to right in a line that begins
    /// with [start].
    String look(String start) {
      final painter = TextPainter(
        text: TextSpan(text: '$start$words'),
        textDirection: TextDirection.rtl,
      )..layout();
      addTearDown(painter.dispose);
      double leftOf(int index) => painter
          .getBoxesForSelection(
            TextSelection(baseOffset: index, extentOffset: index + 1),
          )
          .single
          .left;
      final first = start.indexOf(name);
      final places = [
        for (var i = 0; i < name.length; i++)
          (sign: name[i], left: leftOf(first + i)),
      ]..sort((a, b) => a.left.compareTo(b.left));
      return places.map((place) => place.sign).join();
    }

    expect(look(name), isNot(name), reason: 'the signs change sides');
    expect(look(isolated(name)), name);
  });
}
