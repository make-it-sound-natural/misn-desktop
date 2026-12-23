import 'dart:ui' show clampDouble;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';

/// The handle between two fields that stand side by side. It gives one of them
/// more room and the other one less.
///
/// It is moved with the pointer or with the arrow keys. A double click puts it
/// back. It is [width] wide and as high as the parent wants it to be.
///
/// A pointer a little beside it takes it too, unless something lies above it
/// there. So it is best the last child of a [Stack] that has both fields.
class AppSplitter extends StatefulWidget {
  /// Creates a handle.
  const AppSplitter({
    required this.value,
    required this.min,
    required this.max,
    required this.initialValue,
    required this.onChanged,
    required this.extent,
    required this.semanticLabel,
    super.key,
    this.onChangeEnd,
  });

  /// Room that the handle takes between the fields.
  static const double width = 12;

  /// Share of the room that belongs to the first field, 0 to 1.
  final double value;

  /// The smallest share.
  final double min;

  /// The largest share.
  final double max;

  /// The share after a double click.
  final double initialValue;

  /// Called with every new share.
  final ValueChanged<double> onChanged;

  /// Called with the last one when the handle has come to rest.
  final ValueChanged<double>? onChangeEnd;

  /// The room that both fields share, without the handle.
  final double extent;

  /// What is moved here, for a screen reader.
  final String semanticLabel;

  @override
  State<AppSplitter> createState() => _AppSplitterState();
}

class _AppSplitterState extends State<AppSplitter> {
  /// How far an arrow key moves the handle.
  static const double _step = 0.03;

  final OverlayPortalController _cursor = OverlayPortalController();
  bool _isHovered = false;
  bool _isFocused = false;

  /// Where the handle and the pointer were when the drag began.
  ({double value, double pointer})? _drag;

  /// Which way the first field grows.
  double get _forward =>
      Directionality.of(context) == TextDirection.ltr ? 1 : -1;

  double _inside(double value) => clampDouble(value, widget.min, widget.max);

  /// The last share, until its end has been told.
  double? _moved;

  void _set(double value) {
    if (value == (_moved ?? widget.value)) return;
    _moved = value;
    widget.onChanged(value);
  }

  void _finish() {
    if (_moved case final value?) widget.onChangeEnd?.call(value);
    _moved = null;
  }

  /// Moves the handle at once, not along with the pointer.
  void _jump(double value) {
    _set(value);
    _finish();
  }

  void _startDrag(DragDownDetails details) {
    _cursor.show();
    setState(
      () => _drag = (value: widget.value, pointer: details.globalPosition.dx),
    );
  }

  void _moveDrag(DragUpdateDetails details) {
    final drag = _drag;
    if (drag == null || widget.extent <= 0) return;
    final way = (details.globalPosition.dx - drag.pointer) * _forward;
    _set(_inside(drag.value + way / widget.extent));
  }

  void _endDrag() {
    _cursor.hide();
    setState(() => _drag = null);
    _finish();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowLeft => -_forward,
      LogicalKeyboardKey.arrowRight => _forward,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    _jump(_inside(widget.value + _step * direction));
    return KeyEventResult.handled;
  }

  static String _percent(double value) => '${(value * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final less = _inside(widget.value - _step);
    final more = _inside(widget.value + _step);
    return _WideHandle(
      child: Semantics(
        container: true,
        slider: true,
        label: widget.semanticLabel,
        value: _percent(widget.value),
        decreasedValue: _percent(less),
        increasedValue: _percent(more),
        onDecrease: () => _jump(less),
        onIncrease: () => _jump(more),
        child: OverlayPortal(
          controller: _cursor,
          // A quick pointer runs ahead of the handle. It must not turn into the
          // text cursor of the field that it passes.
          overlayChildBuilder: (_) =>
              const MouseRegion(cursor: SystemMouseCursors.resizeLeftRight),
          child: Focus(
            onKeyEvent: _onKey,
            onFocusChange: (value) => setState(() => _isFocused = value),
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              onEnter: (_) => setState(() => _isHovered = true),
              onExit: (_) => setState(() => _isHovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                // The handle stays below the pointer from the first pixel on.
                dragStartBehavior: DragStartBehavior.down,
                onHorizontalDragDown: _startDrag,
                onHorizontalDragUpdate: _moveDrag,
                onHorizontalDragEnd: (_) => _endDrag(),
                onHorizontalDragCancel: _endDrag,
                onDoubleTap: () => _jump(widget.initialValue),
                child: _Grip(
                  isActive: _isHovered || _drag != null,
                  hasRing: _isFocused && InputModality.isKeyboard,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The short line in the middle of the handle.
class _Grip extends StatelessWidget {
  const _Grip({required this.isActive, required this.hasRing});

  final bool isActive;
  final bool hasRing;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return SizedBox(
      width: AppSplitter.width,
      child: Center(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: AppRingShape(
              radius: 2,
              side: hasRing
                  ? BorderSide(color: palette.ink, width: AppRingShape.width)
                  : BorderSide.none,
            ),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: isActive ? 1 : 0),
            duration: AppMotion.of(context, AppMotion.fast),
            curve: Curves.ease,
            builder: (context, share, _) => SizedBox(
              width: 4,
              height: 32 + 24 * share,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.lerp(
                    palette.grey.withValues(alpha: 0.7),
                    palette.ink,
                    share,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets a pointer that is a little beside the handle take it too.
class _WideHandle extends SingleChildRenderObjectWidget {
  const _WideHandle({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWideHandle();
}

class _RenderWideHandle extends RenderProxyBox {
  static const double _reach = 4;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final area = Rect.fromLTRB(-_reach, 0, size.width + _reach, size.height);
    if (!area.contains(position)) return false;
    // Moved, not mapped onto one point: a drag needs the way of the pointer.
    result
      ..addWithPaintOffset(
        offset: Offset(position.dx - size.width / 2, 0),
        position: position,
        hitTest: (result, inside) => child!.hitTest(result, position: inside),
      )
      ..add(BoxHitTestEntry(this, position));
    return true;
  }
}
