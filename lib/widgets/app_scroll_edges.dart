import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';

/// Shows at which edge the scrollable [child] hides more of its content.
///
/// The content fades out there. With [showsLines] a hairline appears instead,
/// between the fixed parts of a dialog and what scrolls between them.
///
/// Tab goes through all of the content before it goes on. What is hidden lies
/// beside or behind the parts around it, so their places do not tell it.
class AppScrollEdges extends StatefulWidget {
  /// Marks the edges of [child], which contains one vertical scrollable.
  const AppScrollEdges({
    required this.child,
    super.key,
    this.showsLines = false,
    this.isBelowFaded = true,
    this.onMoreBelow,
  });

  /// A list, a scroll view, or a text field.
  final Widget child;

  /// Whether the edges are hairlines. Their room is always there.
  final bool showsLines;

  /// Whether the lower edge may fade. It never does while somebody types in a
  /// text field inside: there the new line stands at the lower edge.
  final bool isBelowFaded;

  /// Is told whether there is more below, first when [child] has its size and
  /// then whenever that changes.
  final ValueChanged<bool>? onMoreBelow;

  /// How far the fade reaches from the upper edge into the content.
  static const double above = 28;

  /// How far it reaches from the lower edge.
  static const double below = 44;

  @override
  State<AppScrollEdges> createState() => _AppScrollEdgesState();
}

class _AppScrollEdgesState extends State<AppScrollEdges> {
  bool _hidesAbove = false;
  bool _hidesBelow = false;
  bool? _toldBelow;
  bool _hasFocus = false;

  /// Where the scrollable is, to notice when it is gone.
  BuildContext? _scrollable;

  /// The text field that scrolls, when the scrollable belongs to one.
  EditableTextState? _field;

  /// Hidden points that do not count: rounding, or a letter that hangs a bit
  /// below the last line.
  static const double _slack = 4;

  @override
  void didUpdateWidget(AppScrollEdges oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Something that does not scroll may have taken its place.
      if (_scrollable?.mounted == false) _update(above: false, below: false);
    });
  }

  bool _onNotification(Notification notification) {
    final metrics = switch (notification) {
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      ScrollUpdateNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics == null || metrics.axis != Axis.vertical) return false;
    if (notification is ScrollMetricsNotification) {
      _scrollable = notification.context;
      _field = _scrollable?.findAncestorStateOfType<EditableTextState>();
    }
    final above = metrics.extentBefore > _slack;
    final below = metrics.extentAfter > _slack;
    // Somebody may scroll while the widgets are being built.
    scheduleMicrotask(() => _update(above: above, below: below));
    return false;
  }

  void _update({required bool above, required bool below}) {
    if (!mounted) return;
    if (above != _hidesAbove || below != _hidesBelow) {
      setState(() {
        _hidesAbove = above;
        _hidesBelow = below;
      });
    }
    if (below == _toldBelow) return;
    _toldBelow = below;
    widget.onMoreBelow?.call(below);
  }

  @override
  Widget build(BuildContext context) {
    final isTyping = _hasFocus && _field?.widget.readOnly == false;
    return NotificationListener<Notification>(
      onNotification: _onNotification,
      child: AppFocusGroup(
        child: widget.showsLines
            ? _LinedEdges(
                isAbove: _hidesAbove,
                isBelow: _hidesBelow,
                child: widget.child,
              )
            : Focus(
                canRequestFocus: false,
                skipTraversal: true,
                includeSemantics: false,
                onFocusChange: (value) => setState(() => _hasFocus = value),
                child: _FadedEdges(
                  isAbove: _hidesAbove,
                  isBelow: _hidesBelow && widget.isBelowFaded && !isTyping,
                  child: widget.child,
                ),
              ),
      ),
    );
  }
}

class _LinedEdges extends StatelessWidget {
  const _LinedEdges({
    required this.isAbove,
    required this.isBelow,
    required this.child,
  });

  final bool isAbove;
  final bool isBelow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: AppPalette.of(context).line);
    const none = BorderSide(color: Color(0x00000000));
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: isAbove ? line : none,
          bottom: isBelow ? line : none,
        ),
      ),
      child: child,
    );
  }
}

class _FadedEdges extends SingleChildRenderObjectWidget {
  const _FadedEdges({
    required this.isAbove,
    required this.isBelow,
    required Widget super.child,
  });

  final bool isAbove;
  final bool isBelow;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFadedEdges(isAbove: isAbove, isBelow: isBelow);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFadedEdges).fade(
      isAbove: isAbove,
      isBelow: isBelow,
    );
  }
}

/// Paints its child as it is as long as no edge fades, without a layer.
class _RenderFadedEdges extends RenderProxyBox {
  _RenderFadedEdges({required bool isAbove, required bool isBelow})
    : _isAbove = isAbove,
      _isBelow = isBelow;

  bool _isAbove;
  bool _isBelow;

  void fade({required bool isAbove, required bool isBelow}) {
    if (isAbove == _isAbove && isBelow == _isBelow) return;
    _isAbove = isAbove;
    _isBelow = isBelow;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _isAbove || _isBelow;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!alwaysNeedsCompositing || size.isEmpty) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    const clear = Color(0x00000000);
    const full = Color(0xFF000000);
    final height = size.height;
    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    layer = mask
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, height),
        [
          if (_isAbove) clear else full,
          full,
          full,
          if (_isBelow) clear else full,
        ],
        [
          0,
          math.min(AppScrollEdges.above, height * 0.3) / height,
          1 - math.min(AppScrollEdges.below, height * 0.45) / height,
          1,
        ],
      )
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(mask, super.paint, offset);
  }
}
