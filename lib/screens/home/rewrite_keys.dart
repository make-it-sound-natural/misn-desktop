import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_controller.dart';

/// The keys of the main screen.
///
/// They work wherever the focus is on it, but a text field, a menu, or a
/// slider uses its own keys first.
class RewriteKeys extends StatelessWidget {
  /// Creates the keys.
  const RewriteKeys({required this.rewrite, required this.child, super.key});

  /// What the keys control.
  final RewriteController rewrite;

  /// The screen.
  final Widget child;

  /// One key for each style, by its place: other keyboard layouts have other
  /// characters there.
  static const List<PhysicalKeyboardKey> _digits = [
    PhysicalKeyboardKey.digit1,
    PhysicalKeyboardKey.digit2,
    PhysicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4,
  ];

  KeyEventResult _onKey(BuildContext context, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final (act, repeats) = _actionOf(context, event);
    if (act == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent || repeats) act();
    return KeyEventResult.handled;
  }

  /// What a key does, and whether it does so again and again while it is held
  /// down.
  (VoidCallback? act, bool repeats) _actionOf(
    BuildContext context,
    KeyEvent event,
  ) {
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final hasOthers = keyboard.isControlPressed || keyboard.isShiftPressed;
    if (hasOthers) return (null, false);
    return switch ((keyboard.isMetaPressed, keyboard.isAltPressed)) {
      (true, false) => (_isEnter(key) ? rewrite.toggle : null, false),
      (false, true) => (_withOption(event), false),
      (false, false) when key == LogicalKeyboardKey.escape => (
        _escape(),
        false,
      ),
      (false, false) => (_arrow(context, key), true),
      _ => (null, false),
    };
  }

  /// Escape goes back by one step.
  VoidCallback? _escape() {
    final flow = rewrite.state;
    if (flow.isProcessing) return rewrite.cancel;
    if (flow.openedIndex != null) return () => rewrite.openCorrections(null);
    return null;
  }

  /// ⌥1 to ⌥4 highlight a style, ⌥↵ applies it.
  VoidCallback? _withOption(KeyEvent event) {
    if (!rewrite.state.hasVariants) return null;
    // They type characters, so they stay free for somebody who writes on in
    // one of the fields.
    if (rewrite.isWritingOn && _isInTextField) return null;
    if (_isEnter(event.logicalKey)) return rewrite.applyChosen;
    final digit = _digits.indexOf(event.physicalKey);
    if (digit == -1) return null;
    final index = rewrite.state.indexOf(CorrectionVariantKind.values[digit]);
    return () {
      if (index != null) rewrite.choose(index);
    };
  }

  /// ← and → go from style to style.
  VoidCallback? _arrow(BuildContext context, LogicalKeyboardKey key) {
    if (!rewrite.state.hasVariants || _isInTextField) return null;
    final isMirrored = Directionality.of(context) == TextDirection.rtl;
    final steps = switch (key) {
      LogicalKeyboardKey.arrowLeft => isMirrored ? 1 : -1,
      LogicalKeyboardKey.arrowRight => isMirrored ? -1 : 1,
      _ => null,
    };
    return steps == null ? null : () => rewrite.chooseBeside(steps);
  }

  static bool _isEnter(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter;

  static bool get _isInTextField {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    // While nothing in it has the focus, the scope has it itself. So the keys
    // also work after a click on the empty page.
    return FocusScope(
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(context, event),
      child: child,
    );
  }
}
