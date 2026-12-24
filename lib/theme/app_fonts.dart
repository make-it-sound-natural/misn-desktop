/// The names of the bundled font and of what draws the signs it lacks.
abstract final class AppFonts {
  /// The bundled font, see `pubspec.yaml`.
  static const String family = 'Rubik';

  /// The font of macOS draws ⌘ and the other signs that [family] lacks. It
  /// has no ↵ itself, macOS takes that from Lucida Grande.
  static const List<String> fallback = ['.AppleSystemUIFont', 'Lucida Grande'];
}
