import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';

/// Names of taken keyboard shortcuts in the language of the app.
extension ShortcutConflictLocalizations on AppLocalizations {
  /// The name to show for [nativeName], the English name that the native code
  /// gives when a new shortcut is already taken.
  ///
  /// A name that is not known here is returned as it came.
  String shortcutConflictName(String nativeName) => switch (nativeName) {
    'Correction Shortcut' => shortcutCorrection,
    'Replace Context Shortcut' => shortcutReplaceContext,
    'Append Context Shortcut' => shortcutAppendContext,
    'Copy' => systemShortcutCopy,
    'Paste' => systemShortcutPaste,
    'Cut' => systemShortcutCut,
    'Undo' => systemShortcutUndo,
    'Select All' => systemShortcutSelectAll,
    'Quit' => systemShortcutQuit,
    'Close Window' => systemShortcutCloseWindow,
    'Spotlight' => systemShortcutSpotlight,
    'App Switcher' => systemShortcutAppSwitcher,
    'Screenshots' => systemShortcutScreenshots,
    _ => nativeName,
  };
}
