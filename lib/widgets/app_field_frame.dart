import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

/// The box around a text field of a dialog.
///
/// It has the field colour of the place. A frame shows where somebody types,
/// or that something is wrong. The frame lies over the edge of the box, so
/// nothing moves when it appears.
class AppFieldFrame extends StatefulWidget {
  /// Creates a box around [child], which contains one text field.
  const AppFieldFrame({
    required this.child,
    super.key,
    this.radius = 20,
    this.isEnabled = true,
    this.isWrong = false,
    this.showsPointer = false,
  });

  /// The text field.
  final Widget child;

  /// Radius of the corners.
  final double radius;

  /// Whether the field can be used. Otherwise the box is grey.
  final bool isEnabled;

  /// Whether something is wrong with the content. Then the box is red.
  final bool isWrong;

  /// Whether the box gets a little darker under the pointer.
  final bool showsPointer;

  @override
  State<AppFieldFrame> createState() => _AppFieldFrameState();
}

class _AppFieldFrameState extends State<AppFieldFrame> {
  bool _isHovered = false;
  bool _hasFocus = false;

  Color _fillOf(AppPalette palette, AppHue hue) {
    if (!widget.isEnabled) {
      return Color.lerp(palette.raised, palette.grey, 0.15)!;
    }
    return _isHovered && widget.showsPointer && !_hasFocus
        ? Color.lerp(hue.field, hue.solid, 0.07)!
        : hue.field;
  }

  BorderSide _frameOf(AppPalette palette, AppHue hue) {
    final color = widget.isWrong ? palette.bad : hue.solid;
    if (_hasFocus) return BorderSide(color: color, width: 3);
    if (widget.isWrong) return BorderSide(color: color, width: 2);
    return BorderSide(color: color.withValues(alpha: 0), width: 0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hue = widget.isWrong
        ? palette.onRaised(palette.red)
        : AppHueScope.of(context);
    final corners = BorderRadius.circular(widget.radius);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (value) => setState(() => _hasFocus = value),
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          curve: Curves.ease,
          decoration: BoxDecoration(
            color: _fillOf(palette, hue),
            borderRadius: corners,
          ),
          foregroundDecoration: BoxDecoration(
            border: Border.fromBorderSide(_frameOf(palette, hue)),
            borderRadius: corners,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
