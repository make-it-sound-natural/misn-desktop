import 'dart:math' as math;

import 'package:flutter/rendering.dart';

/// Where a message stands on a screen.
enum AppToastPlacement {
  /// Beside the main button.
  beside,

  /// Over the lower edge of a page.
  below,
}

/// Gives a message its place in the window, and as much room as it has there.
///
/// Without a [placement] it stands over the lower edge as well.
class AppToastLayout extends SingleChildLayoutDelegate {
  /// Puts a message at [place].
  const AppToastLayout({
    required this.place,
    required this.placement,
    required this.textDirection,
    this.room,
  });

  /// Width of the rim that sets a message off from what it covers.
  static const double rim = 4;

  /// Space between the edge of the window and a message.
  static const double _margin = 20;

  /// Space between the lower edge of the page and a message.
  static const double _bottom = 24;

  /// From the middle of the main button to a message beside it.
  static const double _fromButton = 54;

  static const double _maxWidth = 620;

  /// The main button or the page, or null for the whole window.
  final Rect? place;

  /// Where the message stands there.
  final AppToastPlacement? placement;

  /// On which side of the button a message stands.
  final TextDirection textDirection;

  /// How far from the middle of the button there is nothing to cover, or null
  /// when nothing stands around it.
  final ({double above, double below})? room;

  Rect _placeIn(Size window) => place ?? Offset.zero & window;

  /// The top of a message beside a button with this [middle]. It stands in the
  /// middle too, but a message of several lines moves down into its [room]. One
  /// that is higher than this room comes back.
  double _topBeside(double middle, double height) => math.max(
    middle - height / 2,
    switch (room) {
      (:final above, :final below) => math.min(
        middle - above + rim,
        middle + below - rim - height,
      ),
      null => double.negativeInfinity,
    },
  );

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final window = constraints.biggest;
    final place = _placeIn(window);
    final middle = place.center;
    final (width, height) = switch (placement) {
      AppToastPlacement.beside => (
        switch (textDirection) {
              TextDirection.ltr => window.width - middle.dx,
              TextDirection.rtl => middle.dx,
            } -
            _fromButton -
            _margin,
        2 * math.min(middle.dy, window.height - middle.dy) - 2 * _margin,
      ),
      _ => (
        math.min(_maxWidth, place.width - 2 * _margin),
        place.height - 2 * _bottom,
      ),
    };
    // A screen that slides in can still be outside of the window.
    return BoxConstraints.loose(
      Size(math.max(0, width), math.max(0, height)),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final place = _placeIn(size);
    final middle = place.center;
    return switch (placement) {
      AppToastPlacement.beside => Offset(
        switch (textDirection) {
          TextDirection.ltr => middle.dx + _fromButton,
          TextDirection.rtl => middle.dx - _fromButton - childSize.width,
        },
        _topBeside(middle.dy, childSize.height),
      ),
      _ => Offset(
        middle.dx - childSize.width / 2,
        place.bottom - _bottom - childSize.height,
      ),
    };
  }

  @override
  bool shouldRelayout(AppToastLayout oldDelegate) =>
      place != oldDelegate.place ||
      placement != oldDelegate.placement ||
      room != oldDelegate.room ||
      textDirection != oldDelegate.textDirection;
}
