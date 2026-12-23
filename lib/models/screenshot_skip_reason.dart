/// Why the model got no screenshot although the user wants to send one.
///
/// Native sends the names of these values, see `ScreenshotCapturer.swift`.
enum ScreenshotSkipReason {
  /// This version of macOS is too old.
  unsupported,

  /// macOS does not allow Screen Recording.
  permission,

  /// The window was not found.
  window,

  /// macOS has reported an error.
  failed;

  /// The reason that native calls [name].
  static ScreenshotSkipReason fromName(Object? name) =>
      values.asNameMap()[name] ?? failed;
}
