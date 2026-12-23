import 'dart:ui';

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
}
