import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_off_fade.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';

/// Turns a setting on and off, in the colour of the nearest [AppHueScope].
///
/// To the code around it this is a [Switch]. Only the look is its own.
class AppSwitch extends Switch {
  /// Creates a switch. Without [onChanged] it can not be used.
  const AppSwitch({required super.value, required super.onChanged, super.key});

  /// The room that a switch takes, for a place that still waits for it.
  static const Size size = Size(58, 34);

  @override
  Widget build(BuildContext context) =>
      _SwitchControl(isOn: value, onChanged: onChanged);
}

class _SwitchControl extends StatefulWidget {
  const _SwitchControl({required this.isOn, required this.onChanged});

  final bool isOn;
  final ValueChanged<bool>? onChanged;

  @override
  State<_SwitchControl> createState() => _SwitchControlState();
}

class _SwitchControlState extends State<_SwitchControl> {
  final FocusNode _focus = FocusNode(debugLabel: 'AppSwitch');

  void _toggle() => widget.onChanged?.call(!widget.isOn);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.onChanged != null;
    return Semantics(
      toggled: widget.isOn,
      enabled: isEnabled,
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, _) => AppTap(
          focusNode: _focus,
          // Many settings turn their switch off while they are being saved.
          // It keeps the focus then, or the next key would reach nothing.
          onTap: isEnabled || _focus.hasFocus ? _toggle : null,
          builder: (context, state) => AppOffFade(
            isOff: !isEnabled,
            child: _SwitchLook(
              isOn: widget.isOn,
              isPressed: isEnabled && state.isPressed,
            ),
          ),
        ),
      ),
    );
  }
}

/// The track and the knob. The knob gets wider while it is pressed.
class _SwitchLook extends StatelessWidget {
  const _SwitchLook({required this.isOn, required this.isPressed});

  final bool isOn;
  final bool isPressed;

  static const double _inset = 4;
  static const double _knob = 26;
  static const double _pressedKnob = 30;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final off = Color.lerp(palette.grey, palette.ink, 0.18);
    final on = AppHueScope.of(context).solid;
    final fast = AppMotion.of(context, AppMotion.fast);
    final width = isPressed ? _pressedKnob : _knob;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isOn ? 1 : 0),
      duration: fast,
      curve: Curves.ease,
      builder: (context, share, knob) => DecoratedBox(
        decoration: BoxDecoration(
          color: Color.lerp(off, on, share),
          borderRadius: BorderRadius.circular(AppSwitch.size.height / 2),
        ),
        child: knob,
      ),
      child: SizedBox.fromSize(
        size: AppSwitch.size,
        child: Stack(
          children: [
            AnimatedPositionedDirectional(
              duration: AppMotion.of(context, AppMotion.move),
              curve: AppMotion.curve,
              top: _inset,
              start: isOn ? AppSwitch.size.width - _inset - width : _inset,
              child: AnimatedContainer(
                duration: fast,
                curve: Curves.ease,
                width: width,
                height: _knob,
                decoration: BoxDecoration(
                  color: AppPalette.of(context).knob,
                  borderRadius: BorderRadius.circular(_knob / 2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
