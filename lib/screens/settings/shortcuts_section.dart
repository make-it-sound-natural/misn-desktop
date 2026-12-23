import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/shortcut_change_dialog.dart';

/// The shortcuts that work in every app. The user can choose their keys.
enum _Shortcut {
  correction(AppDefaults.correctionShortcut),
  replace(AppDefaults.replaceShortcut),
  append(AppDefaults.appendShortcut);

  const _Shortcut(this.defaultKeys);

  final String defaultKeys;

  String nameIn(AppLocalizations l10n) => switch (this) {
    correction => l10n.shortcutCorrection,
    replace => l10n.shortcutReplaceContext,
    append => l10n.shortcutAppendContext,
  };

  String noteIn(AppLocalizations l10n) => switch (this) {
    correction => l10n.shortcutCorrectionDescription,
    replace => l10n.shortcutReplaceContextDescription,
    append => l10n.shortcutAppendContextDescription,
  };
}

/// The page of the shortcuts: those that can be changed, and the keys that
/// always stay the same.
class ShortcutsSettingsSection extends StatefulWidget {
  /// Creates the page.
  const ShortcutsSettingsSection({super.key});

  @override
  State<ShortcutsSettingsSection> createState() =>
      _ShortcutsSettingsSectionState();
}

class _ShortcutsSettingsSectionState extends State<ShortcutsSettingsSection> {
  final _settings = SettingsService();
  final _service = ShortcutService();

  /// The keys as they are saved, for example `cmd+shift+k`.
  final Map<_Shortcut, String> _keys = {
    for (final shortcut in _Shortcut.values) shortcut: shortcut.defaultKeys,
  };

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final keys = {
      _Shortcut.correction: await _settings.getShortcut(),
      _Shortcut.replace: await _settings.getReplaceShortcut(),
      _Shortcut.append: await _settings.getAppendShortcut(),
    };
    if (mounted) setState(() => _keys.addAll(keys));
  }

  Future<void> _save(_Shortcut shortcut, String keys) => switch (shortcut) {
    _Shortcut.correction => _settings.setShortcut(keys),
    _Shortcut.replace => _settings.setReplaceShortcut(keys),
    _Shortcut.append => _settings.setAppendShortcut(keys),
  };

  Future<void> _register(_Shortcut shortcut, String keys) => switch (shortcut) {
    _Shortcut.correction => _service.updateShortcut(keys),
    _Shortcut.replace => _service.updateReplaceShortcut(keys),
    _Shortcut.append => _service.updateAppendShortcut(keys),
  };

  Future<void> _change(_Shortcut shortcut) async {
    final l10n = AppLocalizations.of(context)!;
    final keys = await showAppDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ShortcutChangeDialog(
        name: shortcut.nameIn(l10n),
        currentShortcut: _keys[shortcut]!,
      ),
    );
    if (keys == null) return;
    await _save(shortcut, keys);
    await _register(shortcut, keys);
    if (!mounted) return;
    setState(() => _keys[shortcut] = keys);
    showAppToast(context, l10n.shortcutSaved, kind: AppToastKind.success);
  }

  Future<void> _reset() async {
    final l10n = AppLocalizations.of(context)!;
    final isSure = await showAppConfirmDialog(
      context: context,
      title: l10n.shortcutsResetTitle,
      message: AppParagraph(l10n.shortcutsResetConfirm),
      confirmLabel: l10n.shortcutsReset,
      cancelLabel: l10n.cancel,
      isDestructive: false,
    );
    if (!isSure) return;
    await _settings.resetShortcutsToDefaults();
    // macOS does not give keys to a shortcut while another one of the app
    // still has them. So all of them let go first.
    await _service.disableShortcuts();
    for (final shortcut in _Shortcut.values) {
      await _register(shortcut, shortcut.defaultKeys);
    }
    if (!mounted) return;
    setState(() {
      for (final shortcut in _Shortcut.values) {
        _keys[shortcut] = shortcut.defaultKeys;
      }
    });
    showAppToast(context, l10n.shortcutsResetDone, kind: AppToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSettingsRows(
          children: [
            for (final shortcut in _Shortcut.values)
              AppSettingsRow(
                title: shortcut.nameIn(l10n),
                subtitle: shortcut.noteIn(l10n),
                trailing: _KeysWithButton(
                  keys: _keys[shortcut]!,
                  button: OutlinedButton(
                    key: Key('shortcuts-change-${shortcut.name}'),
                    onPressed: () => _change(shortcut),
                    child: Text(
                      l10n.changeShortcut,
                      semanticsLabel:
                          '${l10n.changeShortcut}, ${shortcut.nameIn(l10n)}',
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  key: const Key('shortcuts-reset'),
                  onPressed: _reset,
                  child: AppButtonLabel(
                    icon: AppIcons.undo,
                    text: l10n.shortcutsReset,
                  ),
                ),
              ),
            ),
          ],
        ),
        AppSettingsGroup(
          title: l10n.shortcutsFixedTitle,
          note: l10n.shortcutsFixedNote,
        ),
        AppSettingsRow(
          title: l10n.changeStyle,
          subtitle: l10n.changeStyleDescription,
          isWide: true,
          trailing: const _StyleKeys(),
        ),
      ],
    );
  }
}

class _KeysWithButton extends StatelessWidget {
  const _KeysWithButton({required this.keys, required this.button});

  final String keys;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _LeftToRight(
          child: AppKeyCaps(
            keys: AppKeyCaps.keysOf(
              ShortcutFormatter.formatShortcutDisplay(keys),
            ),
            isBig: true,
          ),
        ),
        button,
      ],
    );
  }
}

/// ⌥1 to ⌥4, each beside the style that it shows.
class _StyleKeys extends StatelessWidget {
  const _StyleKeys();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    return Wrap(
      spacing: 26,
      runSpacing: 10,
      children: [
        for (final style in CorrectionVariantKind.values)
          MergeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 9,
              children: [
                _LeftToRight(
                  child: AppKeyCaps(
                    keys: ['⌥${style.index + 1}'],
                    size: AppKeyCapSize.name,
                    color: palette.ofTone(style).field,
                    ink: palette.ofTone(style).ink,
                  ),
                ),
                Flexible(child: Text(l10n.correctionVariantLabel(style))),
              ],
            ),
          ),
      ],
    );
  }
}

/// Keys are written like this in every language.
class _LeftToRight extends StatelessWidget {
  const _LeftToRight({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Directionality(textDirection: TextDirection.ltr, child: child);
}
