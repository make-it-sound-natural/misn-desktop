import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Makes the margin of the text field [child] a part of what scrolls.
///
/// A field itself scrolls only where its lines are, and its scrollbar covers
/// their ends. Here the scrollbar stands beside them, and the margin takes the
/// wheel and the pointer like the lines.
class TextFieldMargin extends StatelessWidget {
  /// Creates the frame around [child].
  const TextFieldMargin({
    required this.margin,
    required this.scrollbarInset,
    required this.child,
    super.key,
  });

  /// The padding of the content of [child].
  final EdgeInsetsGeometry margin;

  /// Space between the scrollbar and the edge of the field.
  final double scrollbarInset;

  /// Contains one text field with several lines.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final margin = this.margin.resolve(direction);
    final beside = direction == TextDirection.ltr ? margin.right : margin.left;
    return ScrollbarTheme(
      data: ScrollbarTheme.of(
        context,
      ).copyWith(crossAxisMargin: scrollbarInset - beside),
      child: _Margin(margin: margin, child: child),
    );
  }
}

class _Margin extends SingleChildRenderObjectWidget {
  const _Margin({required this.margin, required Widget super.child});

  final EdgeInsets margin;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMargin(margin);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMargin).margin = margin;
}

class _RenderMargin extends RenderProxyBox {
  _RenderMargin(this.margin);

  EdgeInsets margin;

  /// Finds what lies at [position], or in the margin what lies next to it.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final lines = margin.deflateRect(Offset.zero & size);
    return super.hitTestChildren(
      result,
      position: Offset(
        position.dx.clamp(lines.left, math.max(lines.left, lines.right - 1)),
        position.dy.clamp(lines.top, math.max(lines.top, lines.bottom - 1)),
      ),
    );
  }
}
