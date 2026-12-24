/// What already uses the keys of a shortcut.
///
/// Native sends the names of these values, see `ShortcutManager.swift`.
enum ShortcutOwner {
  /// Our shortcut that rewrites the selected text.
  correction,

  /// Our shortcut that replaces the context.
  replaceContext,

  /// Our shortcut that adds to the context.
  appendContext,

  /// ⌘C of every app.
  copy,

  /// ⌘V of every app.
  paste,

  /// ⌘X of every app.
  cut,

  /// ⌘Z of every app.
  undo,

  /// ⌘A of every app.
  selectAll,

  /// ⌘Q of every app.
  quit,

  /// ⌘W of every app.
  closeWindow,

  /// ⌘Space of macOS.
  spotlight,

  /// ⌘⇥ of macOS.
  appSwitcher,

  /// ⇧⌘3, ⇧⌘4 and ⇧⌘5 of macOS.
  screenshots;

  /// The owner that native calls [name], or null when it is nobody we know.
  static ShortcutOwner? fromName(Object? name) => values.asNameMap()[name];
}
