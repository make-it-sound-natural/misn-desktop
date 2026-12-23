import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';

void main() {
  test('a key without a character is shown with its sign', () {
    for (final (shortcut, shown) in const [
      ('cmd+enter', '⌘↵'),
      ('cmd+shift+backspace', '⌘⇧⌫'),
      ('ctrl+arrow left', '⌃←'),
      ('ctrl+arrow right', '⌃→'),
      ('ctrl+arrow up', '⌃↑'),
      ('ctrl+arrow down', '⌃↓'),
      ('cmd+f12', '⌘F12'),
    ]) {
      expect(ShortcutFormatter.formatShortcutDisplay(shortcut), shown);
    }
  });
}
