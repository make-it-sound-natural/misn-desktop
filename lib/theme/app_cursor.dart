/// The cursor in the text fields: thin, and as high as the letters.
abstract final class AppCursor {
  /// How wide it is.
  static const double width = 1;

  /// What Flutter keeps free for it at the end of a line, on the right also
  /// when the text runs from right to left. It is a part of the margin there.
  static const double room = width + 1;

  /// How high it is beside letters of [fontSize]. Flutter adds two points on
  /// macOS.
  static double heightFor(double fontSize) => fontSize * 1.22 - 2;
}
