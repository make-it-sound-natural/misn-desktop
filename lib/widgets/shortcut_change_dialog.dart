import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recorder_stage.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recording.dart';

/// Records a new shortcut.
///
/// It closes with the shortcut, for example `cmd+shift+k`, after native has
/// said that it is free, or with null.
///
/// Every key belongs to the recorder and goes no further, neither to the menus
/// of the app nor to macOS. Only Tab leads to the buttons as usual, Enter and
/// Space press the one that has the focus, and Escape closes the dialog. Open
/// it with a barrier that cannot be clicked, or a click beside it throws the
/// recorded keys away.
class ShortcutChangeDialog extends StatefulWidget {
  /// Creates a dialog that changes the shortcut called [name].
  const ShortcutChangeDialog({
    required this.name,
    required this.currentShortcut,
    super.key,
  });

  /// What the shortcut does.
  final String name;

  /// The shortcut of today, as it is saved.
  final String currentShortcut;

  @override
  State<ShortcutChangeDialog> createState() => _ShortcutChangeDialogState();
}

class _ShortcutChangeDialogState extends State<ShortcutChangeDialog> {
  /// The recorders on the screen. A closed one is there for a moment longer,
  /// and by then the next one may be open.
  static int _count = 0;

  /// What native was told last.
  static bool _areShortcutsOff = false;

  final ShortcutService _service = ShortcutService();
  final ShortcutRecording _recording = ShortcutRecording();

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Another app gets the release of the keys that are still held down.
      onInactive: _recording.abandon,
      onStateChange: (_) => _switchShortcuts(),
    );
    _count++;
    _switchShortcuts();
    unawaited(_readKeyNames());
  }

  @override
  void dispose() {
    _count--;
    _switchShortcuts();
    _lifecycle.dispose();
    _recording.dispose();
    super.dispose();
  }

  /// Turns the shortcuts of today off while a recorder gets the keys, or they
  /// would act instead of being recorded. In other apps they go on working,
  /// also when a recorder is still open in a window that is hidden.
  void _switchShortcuts() {
    final state = WidgetsBinding.instance.lifecycleState;
    final isActive = state == null || state == AppLifecycleState.resumed;
    final areOff = _count > 0 && isActive;
    if (areOff == _areShortcutsOff) return;
    _areShortcutsOff = areOff;
    unawaited(
      areOff ? _service.disableShortcuts() : _service.enableShortcuts(),
    );
  }

  Future<void> _readKeyNames() async =>
      _recording.keyNames = await _service.getKeyNames();

  KeyEventResult _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final isPlain =
        !keyboard.isMetaPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed;
    if (isPlain && _isForButtons(event)) {
      if (_recording.state != ShortcutRecordingState.recording) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent) {
        // ⇧ looked like the start of a shortcut until Tab followed. This
        // brings back buttons that Tab can only find after the next frame.
        _recording.abandon();
        WidgetsBinding.instance.addPostFrameCallback((_) => _moveFocus());
        return KeyEventResult.handled;
      }
    }
    if (event is KeyDownEvent) {
      _leaveButtons();
      // The user can have taken another keyboard since the last recording.
      if (_recording.state != ShortcutRecordingState.recording) {
        unawaited(_readKeyNames());
      }
    }
    if (isPlain &&
        _isEnter(event) &&
        _recording.state == ShortcutRecordingState.valid) {
      if (event is KeyDownEvent) unawaited(_save());
    } else {
      _recording.onKey(event);
    }
    return KeyEventResult.handled;
  }

  /// Whether a key moves between the buttons or presses one.
  static bool _isForButtons(KeyEvent event) => switch (event.logicalKey) {
    LogicalKeyboardKey.tab => true,
    LogicalKeyboardKey.space => _isOnButton,
    LogicalKeyboardKey.shiftLeft ||
    LogicalKeyboardKey.shiftRight => _isOnButton && event is KeyDownEvent,
    _ => _isOnButton && _isEnter(event),
  };

  static bool _isEnter(KeyEvent event) =>
      event.logicalKey == LogicalKeyboardKey.enter ||
      event.logicalKey == LogicalKeyboardKey.numpadEnter;

  static bool get _isOnButton {
    final focus = FocusManager.instance.primaryFocus;
    return focus != null && !focus.skipTraversal;
  }

  static void _moveFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (HardwareKeyboard.instance.isShiftPressed) {
      focus?.previousFocus();
    } else {
      focus?.nextFocus();
    }
  }

  /// Gives the focus back to the dialog, so that the next Enter does not press
  /// a button.
  void _leaveButtons() {
    if (_isOnButton) FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _save() async {
    if (_recording.state != ShortcutRecordingState.valid) return;
    final shortcut = _recording.shortcut;
    _leaveButtons();
    // Native would say that the shortcut of today is taken: by itself.
    if (shortcut != widget.currentShortcut) {
      _recording.validate();
      final (:isValid, :takenBy) = await _service.validateShortcut(shortcut);
      // A dialog that was closed meanwhile stays mounted for a moment.
      if (!mounted || ModalRoute.of(context)?.isActive != true) return;
      if (!isValid) {
        _recording.refuse(takenBy: takenBy);
        return;
      }
    }
    Navigator.of(context).pop(shortcut);
  }

  void _clear() {
    _leaveButtons();
    _recording.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) => _onKey(event),
      child: ListenableBuilder(
        listenable: _recording,
        builder: (context, _) => AppDialogShell(
          title: l10n.changeShortcutTitle,
          subtitleWidget: AppKeySentence(
            parts: [
              AppKeySentencePart.name(widget.name),
              AppKeySentencePart.words(l10n.changeShortcutNow),
              AppKeySentencePart.keys(
                AppKeyCaps.keysOf(
                  ShortcutFormatter.formatShortcutDisplay(
                    widget.currentShortcut,
                  ),
                ),
              ),
            ],
            capColor: palette.isDark ? palette.muteStrong : null,
          ),
          content: ShortcutRecorderStage(
            state: _recording.state,
            shortcut: _recording.shortcut,
            takenBy: _recording.takenBy,
          ),
          leadingAction: _canClear
              ? TextButton(
                  onPressed: _clear,
                  child: AppButtonLabel(icon: AppIcons.undo, text: l10n.clear),
                )
              : null,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: _recording.state == ShortcutRecordingState.valid
                  ? _save
                  : null,
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }

  bool get _canClear => switch (_recording.state) {
    ShortcutRecordingState.valid ||
    ShortcutRecordingState.invalid ||
    ShortcutRecordingState.refused => true,
    ShortcutRecordingState.idle ||
    ShortcutRecordingState.recording ||
    ShortcutRecordingState.validating => false,
  };
}
