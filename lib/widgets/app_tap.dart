import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_focus_ring.dart';

/// What the pointer and the keyboard do to a control right now.
typedef AppTapState = ({bool isHovered, bool isPressed, bool isFocused});

/// A control with a look of its own.
///
/// It handles the pointer, Enter and Space, and draws the focus ring. Buttons
/// that look like buttons use the widgets of Flutter instead. The caller adds
/// the [Semantics], because only it knows whether this is a tab, a choice, or
/// a button.
class AppTap extends StatefulWidget {
  /// Creates a control.
  const AppTap({
    required this.onTap,
    required this.builder,
    super.key,
    this.radius,
    this.ringGap = AppRingShape.usualGap,
    this.focusNode,
    this.autofocus = false,
    this.isTraversable = true,
    this.showsRing = true,
    this.onFocusChange,
  });

  /// What a click, Enter, or Space does. Null turns the control off.
  final VoidCallback? onTap;

  /// Draws the control.
  final Widget Function(BuildContext context, AppTapState state) builder;

  /// Radius of the corners of the focus ring, or null for round ends.
  final double? radius;

  /// Space between the control and the focus ring. A small control that stands
  /// close to others has none.
  final double ringGap;

  /// Focus node, for controls that move the focus themselves.
  final FocusNode? focusNode;

  /// Whether the control takes the focus when it appears.
  final bool autofocus;

  /// Whether Tab reaches the control. Of a row of choices only one is reached.
  final bool isTraversable;

  /// Whether the control draws the focus ring. Where something would cover
  /// it, the ring has to be drawn above that.
  final bool showsRing;

  /// Is told when the control gets or loses the focus.
  final ValueChanged<bool>? onFocusChange;

  @override
  State<AppTap> createState() => _AppTapState();
}

class _AppTapState extends State<AppTap> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  bool get _isEnabled => widget.onTap != null;

  void _press(bool isPressed) {
    if (_isPressed == isPressed || !mounted) return;
    setState(() => _isPressed = isPressed);
  }

  void _focus(bool isFocused) {
    setState(() => _isFocused = isFocused);
    widget.onFocusChange?.call(isFocused);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Actions(
        actions: {
          if (_isEnabled)
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap?.call();
                return null;
              },
            ),
        },
        child: Focus(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          // A control that is off only while its value is being saved keeps the
          // focus, otherwise the keyboard would have to start anew.
          canRequestFocus: _isEnabled || _isFocused,
          skipTraversal: !widget.isTraversable,
          onFocusChange: _focus,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onTapDown: _isEnabled ? (_) => _press(true) : null,
            onTapUp: _isEnabled ? (_) => _press(false) : null,
            onTapCancel: _isEnabled ? () => _press(false) : null,
            child: AppFocusRing(
              isShown:
                  widget.showsRing && _isFocused && InputModality.isKeyboard,
              radius: widget.radius,
              gap: widget.ringGap,
              child: widget.builder(context, (
                isHovered: _isHovered && _isEnabled,
                isPressed: _isPressed && _isEnabled,
                isFocused: _isFocused,
              )),
            ),
          ),
        ),
      ),
    );
  }
}
