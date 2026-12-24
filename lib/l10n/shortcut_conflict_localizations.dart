import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';

/// Names of taken keyboard shortcuts in the language of the app.
extension ShortcutConflictLocalizations on AppLocalizations {
  /// What the user calls the [owner] of a shortcut.
  String shortcutOwnerName(ShortcutOwner owner) => switch (owner) {
    ShortcutOwner.correction => shortcutCorrection,
    ShortcutOwner.replaceContext => shortcutReplaceContext,
    ShortcutOwner.appendContext => shortcutAppendContext,
    ShortcutOwner.copy => systemShortcutCopy,
    ShortcutOwner.paste => systemShortcutPaste,
    ShortcutOwner.cut => systemShortcutCut,
    ShortcutOwner.undo => systemShortcutUndo,
    ShortcutOwner.selectAll => systemShortcutSelectAll,
    ShortcutOwner.quit => systemShortcutQuit,
    ShortcutOwner.closeWindow => systemShortcutCloseWindow,
    ShortcutOwner.spotlight => systemShortcutSpotlight,
    ShortcutOwner.appSwitcher => systemShortcutAppSwitcher,
    ShortcutOwner.screenshots => systemShortcutScreenshots,
  };
}
