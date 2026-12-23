import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/bubble_texts.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';

/// Keeps what macOS draws for this app in line with the window.
///
/// The bubble beside the pointer, the menus, and the panels of macOS get the
/// theme and the text size that the user has chosen here, and the bubble gets
/// its words in the language of the app.
class NativeUiSync with WidgetsBindingObserver {
  /// Creates the sync. Nothing is sent before [start].
  NativeUiSync({
    required AppearanceController appearance,
    ShortcutService? shortcutService,
  }) : _appearance = appearance,
       _service = shortcutService ?? ShortcutService();

  final AppearanceController _appearance;
  final ShortcutService _service;
  ({ThemeMode themeMode, double textScale})? _sentLook;

  /// Sends everything now, and again whenever it changes.
  ///
  /// The bubble can be needed before the window has drawn anything, so this
  /// does not wait for a widget.
  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    _appearance.addListener(_sendLook);
    await _sendLook();
    await _sendWords();
  }

  /// Sends nothing any more.
  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _appearance.removeListener(_sendLook);
  }

  @override
  void didChangeLocales(List<Locale>? locales) => unawaited(_sendWords());

  /// The controller also reports that it saves, and sizes that only the window
  /// has. Native hears of real changes only.
  Future<void> _sendLook() async {
    final look = (
      themeMode: _appearance.themeMode,
      textScale:
          _appearance.preferences.menuFontSize / AppDefaults.menuFontSize,
    );
    if (look == _sentLook) return;
    _sentLook = look;
    await _service.setAppearance(
      themeMode: look.themeMode,
      textScale: look.textScale,
    );
  }

  Future<void> _sendWords() {
    // Chosen like the window does it, so both speak the same language.
    final locale = basicLocaleListResolution(
      WidgetsBinding.instance.platformDispatcher.locales,
      AppLocalizations.supportedLocales,
    );
    return _service.setBubbleTexts(lookupAppLocalizations(locale).bubbleTexts);
  }
}
