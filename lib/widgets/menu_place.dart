import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Places a menu beside the button that has opened it.
///
/// It stands below the button, or above it when it does not fit below and there
/// is more room above. It never leaves the window: what does not fit has to
/// scroll.
class MenuPlace extends SingleChildRenderObjectWidget {
  /// Creates a place for [child].
  const MenuPlace({
    required this.button,
    required this.alignsRight,
    required Widget super.child,
    super.key,
    this.width,
  });

  /// The button, seen from the top left corner of the window.
  final Rect button;

  /// Whether the right edges of both are in line, not the left ones.
  final bool alignsRight;

  /// Width of the menu. By default it is at least as wide as the button.
  final double? width;

  @override
  RenderMenuPlace createRenderObject(BuildContext context) =>
      RenderMenuPlace(this);

  @override
  void updateRenderObject(BuildContext context, RenderMenuPlace renderObject) =>
      renderObject.update(this);
}

/// Lays out a [MenuPlace].
class RenderMenuPlace extends RenderShiftedBox {
  /// Creates the place without its menu.
  RenderMenuPlace(this._place) : super(null);

  /// Room between the menu and the button, and between the menu and the edge of
  /// the window.
  static const double _gap = 8;

  MenuPlace _place;

  /// Takes over what [place] says.
  void update(MenuPlace place) {
    if (place.button != _place.button ||
        place.alignsRight != _place.alignsRight ||
        place.width != _place.width) {
      markNeedsLayout();
    }
    _place = place;
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final menu = child!;
    final button = _place.button;
    final width = math.min(
      _place.width ??
          math.max(button.width, menu.getMaxIntrinsicWidth(double.infinity)),
      math.max<double>(0, size.width - 2 * _gap),
    );

    /// Height of the menu when it may be at most [room] high.
    double heightIn(double room) {
      menu.layout(
        BoxConstraints(
          minWidth: width,
          maxWidth: width,
          maxHeight: math.max(0, room.floorToDouble()),
        ),
        parentUsesSize: true,
      );
      return menu.size.height;
    }

    final most = size.height - 2 * _gap;
    final below = math.min(most, most - button.bottom);
    final above = math.min(most, button.top - 2 * _gap);
    final wanted = heightIn(most);
    final isAbove = wanted > below && above > below;
    final room = isAbove ? above : below;
    final height = wanted > room ? heightIn(room) : wanted;

    final left = _place.alignsRight ? button.right - width : button.left;
    final top = isAbove ? button.top - _gap - height : button.bottom + _gap;
    (menu.parentData! as BoxParentData).offset = Offset(
      _inside(left, width, size.width),
      _inside(top, height, size.height),
    );
  }

  /// [start] in whole pixels, moved so that nothing sticks out of the window.
  double _inside(double start, double length, double window) =>
      math.max(_gap, math.min(start, window - _gap - length)).roundToDouble();
}
