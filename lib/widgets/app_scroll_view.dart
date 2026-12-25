import 'package:flutter/widgets.dart';

/// A [SingleChildScrollView] that always lets a bounce end smoothly.
///
/// On macOS the content can be pulled beyond its end and springs back. A
/// [SingleChildScrollView] that is laid out in the meantime puts it back at
/// once, and any part of the page can cause that: a new text, or a control
/// below the pointer that stands in a [LayoutBuilder]. Use this one instead
/// for everything that scrolls. Its [controller] has to be an
/// [AppScrollController].
class AppScrollView extends StatefulWidget {
  /// Creates a view that scrolls [child] up and down.
  const AppScrollView({
    required this.child,
    super.key,
    this.controller,
    this.primary,
    this.padding,
  });

  /// Everything that scrolls.
  final Widget child;

  /// Moves the content, or is told where it is.
  final ScrollController? controller;

  /// As in [SingleChildScrollView].
  final bool? primary;

  /// Room around the content. It scrolls as well.
  final EdgeInsetsGeometry? padding;

  @override
  State<AppScrollView> createState() => _AppScrollViewState();
}

class _AppScrollViewState extends State<AppScrollView> {
  AppScrollController? _own;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: widget.controller ?? (_own ??= AppScrollController()),
    primary: widget.primary,
    padding: widget.padding,
    child: widget.child,
  );
}

/// The controller of an [AppScrollView].
class AppScrollController extends ScrollController {
  /// Creates a controller.
  AppScrollController();

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _AppScrollPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _AppScrollPosition extends ScrollPositionWithSingleContext {
  _AppScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// The scroll view asks for this when it is laid out and its content is not
  /// in its range. While the user pulls the content beyond its end, or while
  /// it springs back, it is there on purpose.
  @override
  void correctBy(double correction) {
    if (hasContentDimensions && outOfRange) return;
    super.correctBy(correction);
  }
}
