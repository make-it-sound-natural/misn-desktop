import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';

/// What happens to an [AppMenuButton] right now.
typedef AppMenuButtonState = ({
  bool isHovered,
  bool isPressed,
  bool isOpen,
  bool isFocused,
});

/// A control that shows a choice and opens a menu to change it.
///
/// Enter, Space, and the arrows up and down open the menu as well. When the
/// menu closes, the focus is back here.
class AppMenuButton<T> extends StatefulWidget {
  /// Creates a control that looks as [builder] says.
  const AppMenuButton({
    required this.entries,
    required this.selected,
    required this.onSelected,
    required this.semanticLabel,
    required this.semanticValue,
    required this.builder,
    super.key,
    this.isEnabled = true,
    this.menuWidth,
    this.alignsEnd = false,
    this.radius,
  });

  /// The lines of the menu.
  final List<AppMenuEntry<T>> entries;

  /// The value that has been chosen.
  final T? selected;

  /// Called with every choice.
  final ValueChanged<T> onSelected;

  /// What is chosen here, for a screen reader.
  final String? semanticLabel;

  /// What has been chosen, for a screen reader.
  final String semanticValue;

  /// Draws the control.
  final Widget Function(BuildContext context, AppMenuButtonState state) builder;

  /// Whether the menu can be opened.
  final bool isEnabled;

  /// Width of the menu, by default at least that of the control.
  final double? menuWidth;

  /// Whether the menu ends where the control ends.
  final bool alignsEnd;

  /// Radius of the focus ring, or null for round ends.
  final double? radius;

  @override
  State<AppMenuButton<T>> createState() => _AppMenuButtonState<T>();
}

class _AppMenuButtonState<T> extends State<AppMenuButton<T>> {
  final FocusNode _focus = FocusNode(debugLabel: 'AppMenuButton');
  bool _isOpen = false;

  Future<void> _open() async {
    if (!widget.isEnabled || _isOpen) return;
    // The menu gives the focus back to whoever had it.
    _focus.requestFocus();
    setState(() => _isOpen = true);
    final value = await showAppMenu<T>(
      context: context,
      entries: widget.entries,
      semanticLabel: widget.semanticLabel ?? widget.semanticValue,
      selected: widget.selected,
      width: widget.menuWidth,
      alignsEnd: widget.alignsEnd,
    );
    if (!mounted) return;
    setState(() => _isOpen = false);
    if (value != null) widget.onSelected(value);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final opens =
        event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.arrowDown ||
            event.logicalKey == LogicalKeyboardKey.arrowUp);
    if (!opens) return KeyEventResult.ignored;
    unawaited(_open());
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.isEnabled;
    return Semantics(
      button: true,
      enabled: isEnabled,
      expanded: _isOpen,
      label: widget.semanticLabel,
      value: widget.semanticValue,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: _focus,
          builder: (context, _) => AppTap(
            focusNode: _focus,
            radius: widget.radius,
            // Many settings turn their control off while they are being saved.
            // It keeps the focus then, or the next key would reach nothing.
            onTap: isEnabled || _focus.hasFocus ? _open : null,
            builder: (context, state) => ExcludeSemantics(
              child: widget.builder(context, (
                isHovered: isEnabled && state.isHovered,
                isPressed: isEnabled && state.isPressed,
                isOpen: _isOpen,
                isFocused: state.isFocused,
              )),
            ),
          ),
        ),
      ),
    );
  }
}
