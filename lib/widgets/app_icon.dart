import 'package:flutter/material.dart';

/// The outline icons of the app, drawn on a grid of 24 × 24.
///
/// They are lines, not glyphs of a font, because the line is thicker where the
/// words beside them are bolder.
enum AppIcons {
  /// Back to the main screen.
  arrowLeft(_arrowLeft, hasDirection: true),

  /// Something is chosen or done.
  check(_check),

  /// Opens a menu.
  chevronDown(_chevronDown),

  /// Opens and closes the edits of a variant.
  chevronRight(_chevronRight, hasDirection: true),

  /// AI Provider.
  cloud(_cloud),

  /// Shortcuts.
  command(_command),

  /// Copies.
  copy(_copy),

  /// Opens a page in the browser.
  external(_external, hasDirection: true),

  /// A model that is shown.
  eye(_eye),

  /// A model that is hidden.
  eyeOff(_eyeOff),

  /// Shows a folder in Finder.
  folder(_folder),

  /// Settings.
  gear(_gear),

  /// Language.
  globe(_globe),

  /// Permissions.
  lock(_lock),

  /// Edits.
  pen(_pen),

  /// Account.
  person(_person),

  /// Adds.
  plus(_plus),

  /// Updates, and loading a list again.
  refresh(_refresh),

  /// Searches.
  search(_search),

  /// Advanced.
  sliders(_sliders),

  /// Appearance.
  sun(_sun),

  /// Deletes.
  trash(_trash),

  /// Back to the default.
  undo(_undo, hasDirection: true),

  /// Closes.
  x(_x);

  const AppIcons(this._draw, {this.hasDirection = false});

  final Path Function() _draw;

  /// Whether it points somewhere, and the other way in a right-to-left
  /// language.
  final bool hasDirection;
}

/// One of [AppIcons] in the colour and the size of the icons around it.
class AppIcon extends StatelessWidget {
  /// Creates an icon.
  const AppIcon(
    this.icon, {
    super.key,
    this.size,
    this.stroke = 2,
    this.color,
    this.semanticLabel,
  });

  /// What is drawn.
  final AppIcons icon;

  /// Width and height. By default the size of the icon theme.
  final double? size;

  /// Width of the line on the grid of 24.
  final double stroke;

  /// Colour of the line. By default the colour of the icon theme.
  final Color? color;

  /// What screen readers say. A button that shows nothing but an icon needs it:
  /// Flutter does not hand the tooltip of the button over to macOS.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final isRtl = Directionality.maybeOf(context) == TextDirection.rtl;
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size ?? theme.size ?? 18),
          painter: _IconPainter(
            icon,
            isMirrored: icon.hasDirection && isRtl,
            color: color ?? theme.color ?? const Color(0xFF000000),
            stroke: stroke,
          ),
        ),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  const _IconPainter(
    this.icon, {
    required this.isMirrored,
    required this.color,
    required this.stroke,
  });

  final AppIcons icon;
  final bool isMirrored;
  final Color color;
  final double stroke;

  static final Map<AppIcons, Path> _paths = {};

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.shortestSide / 24);
    if (isMirrored) {
      canvas
        ..translate(24, 0)
        ..scale(-1, 1);
    }
    canvas
      ..drawPath(
        _paths.putIfAbsent(icon, icon._draw),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) =>
      oldDelegate.icon != icon ||
      oldDelegate.isMirrored != isMirrored ||
      oldDelegate.color != color ||
      oldDelegate.stroke != stroke;
}

Path _arrowLeft() => Path()
  ..moveTo(20.5, 12)
  ..lineTo(6.5, 12)
  ..moveTo(12.5, 6)
  ..lineTo(6.5, 12)
  ..lineTo(12.5, 18);

Path _check() => Path()
  ..moveTo(5, 12.6)
  ..lineTo(9.6, 17.2)
  ..lineTo(19, 7.6);

Path _chevronDown() => Path()
  ..moveTo(6.5, 9.5)
  ..lineTo(12, 15)
  ..lineTo(17.5, 9.5);

Path _chevronRight() => Path()
  ..moveTo(9.5, 6.5)
  ..lineTo(15, 12)
  ..lineTo(9.5, 17.5);

Path _cloud() => Path()
  ..moveTo(7.2, 18.5)
  ..arcToPoint(const Offset(6.5, 10.15), radius: const Radius.circular(4.2))
  ..arcToPoint(const Offset(17.9, 9.6), radius: const Radius.circular(5.9))
  ..arcToPoint(const Offset(17.3, 18.5), radius: const Radius.circular(4.5))
  ..lineTo(7.2, 18.5)
  ..close();

Path _command() => Path()
  ..moveTo(9, 9)
  ..lineTo(15, 9)
  ..lineTo(15, 15)
  ..lineTo(9, 15)
  ..close()
  ..moveTo(9, 9)
  ..lineTo(6.8, 9)
  ..arcToPoint(
    const Offset(9, 6.8),
    radius: const Radius.circular(2.8),
    largeArc: true,
  )
  ..lineTo(9, 9)
  ..close()
  ..moveTo(15, 9)
  ..lineTo(15, 6.8)
  ..arcToPoint(
    const Offset(17.2, 9),
    radius: const Radius.circular(2.8),
    largeArc: true,
  )
  ..lineTo(15, 9)
  ..close()
  ..moveTo(15, 15)
  ..lineTo(17.2, 15)
  ..arcToPoint(
    const Offset(15, 17.2),
    radius: const Radius.circular(2.8),
    largeArc: true,
  )
  ..lineTo(15, 15)
  ..close()
  ..moveTo(9, 15)
  ..lineTo(9, 17.2)
  ..arcToPoint(
    const Offset(6.8, 15),
    radius: const Radius.circular(2.8),
    largeArc: true,
  )
  ..lineTo(9, 15)
  ..close();

Path _copy() => Path()
  ..moveTo(10, 8.5)
  ..lineTo(18.5, 8.5)
  ..arcToPoint(const Offset(20, 10), radius: const Radius.circular(1.5))
  ..lineTo(20, 18.5)
  ..arcToPoint(const Offset(18.5, 20), radius: const Radius.circular(1.5))
  ..lineTo(10, 20)
  ..arcToPoint(const Offset(8.5, 18.5), radius: const Radius.circular(1.5))
  ..lineTo(8.5, 10)
  ..arcToPoint(const Offset(10, 8.5), radius: const Radius.circular(1.5))
  ..close()
  ..moveTo(15.5, 8.5)
  ..lineTo(15.5, 5.5)
  ..arcToPoint(
    const Offset(14, 4),
    radius: const Radius.circular(1.5),
    clockwise: false,
  )
  ..lineTo(5.5, 4)
  ..arcToPoint(
    const Offset(4, 5.5),
    radius: const Radius.circular(1.5),
    clockwise: false,
  )
  ..lineTo(4, 14)
  ..arcToPoint(
    const Offset(5.5, 15.5),
    radius: const Radius.circular(1.5),
    clockwise: false,
  )
  ..lineTo(8.5, 15.5);

Path _external() => Path()
  ..moveTo(10, 5.5)
  ..lineTo(6, 5.5)
  ..arcToPoint(
    const Offset(4.5, 7),
    radius: const Radius.circular(1.5),
    clockwise: false,
  )
  ..lineTo(4.5, 18)
  ..arcToPoint(
    const Offset(6, 19.5),
    radius: const Radius.circular(1.5),
    clockwise: false,
  )
  ..lineTo(17, 19.5)
  ..arcToPoint(
    const Offset(18.5, 18),
    radius: const Radius.circular(1.5),
    clockwise: false,
  )
  ..lineTo(18.5, 14)
  ..moveTo(14, 4)
  ..lineTo(20, 4)
  ..lineTo(20, 10)
  ..moveTo(20, 4)
  ..lineTo(11.5, 12.5);

Path _eye() => Path()
  ..moveTo(2.5, 12)
  ..cubicTo(2.5, 12, 6, 5.8, 12, 5.8)
  ..cubicTo(18, 5.8, 21.5, 12, 21.5, 12)
  ..cubicTo(21.5, 12, 18, 18.2, 12, 18.2)
  ..cubicTo(6, 18.2, 2.5, 12, 2.5, 12)
  ..close()
  ..moveTo(9.2, 12)
  ..arcToPoint(
    const Offset(14.8, 12),
    radius: const Radius.circular(2.8),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(9.2, 12),
    radius: const Radius.circular(2.8),
    largeArc: true,
    clockwise: false,
  );

Path _eyeOff() => Path()
  ..moveTo(4, 4)
  ..lineTo(20, 20)
  ..moveTo(9.7, 6.1)
  ..arcToPoint(const Offset(12, 5.8), radius: const Radius.circular(9.8))
  ..cubicTo(18, 5.8, 21.5, 12, 21.5, 12)
  ..arcToPoint(const Offset(18.5, 15.6), radius: const Radius.circular(17.5))
  ..moveTo(6.4, 7.8)
  ..arcToPoint(
    const Offset(2.5, 12),
    radius: const Radius.circular(17),
    clockwise: false,
  )
  ..cubicTo(2.5, 12, 6, 18.2, 12, 18.2)
  ..cubicTo(13.4, 18.2, 14.7, 17.9, 15.9, 17.3)
  ..moveTo(10, 10)
  ..arcToPoint(
    const Offset(14, 14),
    radius: const Radius.circular(2.8),
    clockwise: false,
  );

Path _folder() => Path()
  ..moveTo(3.5, 7)
  ..arcToPoint(const Offset(5, 5.5), radius: const Radius.circular(1.5))
  ..lineTo(9, 5.5)
  ..lineTo(11.2, 7.8)
  ..lineTo(19, 7.8)
  ..arcToPoint(const Offset(20.5, 9.3), radius: const Radius.circular(1.5))
  ..lineTo(20.5, 17)
  ..arcToPoint(const Offset(19, 18.5), radius: const Radius.circular(1.5))
  ..lineTo(5, 18.5)
  ..arcToPoint(const Offset(3.5, 17), radius: const Radius.circular(1.5))
  ..lineTo(3.5, 7)
  ..close();

Path _gear() => Path()
  ..moveTo(10.27, 5.53)
  ..lineTo(10.55, 2.81)
  ..lineTo(13.45, 2.81)
  ..lineTo(13.73, 5.53)
  ..lineTo(15.35, 6.2)
  ..lineTo(17.47, 4.48)
  ..lineTo(19.52, 6.53)
  ..lineTo(17.8, 8.65)
  ..lineTo(18.47, 10.27)
  ..lineTo(21.19, 10.55)
  ..lineTo(21.19, 13.45)
  ..lineTo(18.47, 13.73)
  ..lineTo(17.8, 15.35)
  ..lineTo(19.52, 17.47)
  ..lineTo(17.47, 19.52)
  ..lineTo(15.35, 17.8)
  ..lineTo(13.73, 18.47)
  ..lineTo(13.45, 21.19)
  ..lineTo(10.55, 21.19)
  ..lineTo(10.27, 18.47)
  ..lineTo(8.65, 17.8)
  ..lineTo(6.53, 19.52)
  ..lineTo(4.48, 17.47)
  ..lineTo(6.2, 15.35)
  ..lineTo(5.53, 13.73)
  ..lineTo(2.81, 13.45)
  ..lineTo(2.81, 10.55)
  ..lineTo(5.53, 10.27)
  ..lineTo(6.2, 8.65)
  ..lineTo(4.48, 6.53)
  ..lineTo(6.53, 4.48)
  ..lineTo(8.65, 6.2)
  ..close()
  ..moveTo(9, 12)
  ..arcToPoint(
    const Offset(15, 12),
    radius: const Radius.circular(3),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(9, 12),
    radius: const Radius.circular(3),
    largeArc: true,
    clockwise: false,
  );

Path _globe() => Path()
  ..moveTo(3, 12)
  ..arcToPoint(
    const Offset(21, 12),
    radius: const Radius.circular(9),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(3, 12),
    radius: const Radius.circular(9),
    largeArc: true,
    clockwise: false,
  )
  ..moveTo(3.2, 12)
  ..lineTo(20.8, 12)
  ..moveTo(12, 3)
  ..cubicTo(14.7, 5.7, 15.8, 8.7, 15.8, 12)
  ..cubicTo(15.8, 15.3, 14.7, 18.3, 12, 21)
  ..cubicTo(9.3, 18.3, 8.2, 15.3, 8.2, 12)
  ..cubicTo(8.2, 8.7, 9.3, 5.7, 12, 3)
  ..close();

Path _lock() => Path()
  ..moveTo(6.5, 11)
  ..lineTo(17.5, 11)
  ..arcToPoint(const Offset(19, 12.5), radius: const Radius.circular(1.5))
  ..lineTo(19, 19)
  ..arcToPoint(const Offset(17.5, 20.5), radius: const Radius.circular(1.5))
  ..lineTo(6.5, 20.5)
  ..arcToPoint(const Offset(5, 19), radius: const Radius.circular(1.5))
  ..lineTo(5, 12.5)
  ..arcToPoint(const Offset(6.5, 11), radius: const Radius.circular(1.5))
  ..close()
  ..moveTo(8, 11)
  ..lineTo(8, 7.6)
  ..arcToPoint(const Offset(16, 7.6), radius: const Radius.circular(4))
  ..lineTo(16, 11);

Path _pen() => Path()
  ..moveTo(4, 20)
  ..lineTo(4.9, 15.9)
  ..lineTo(15.9, 4.9)
  ..arcToPoint(const Offset(19.1, 8.1), radius: const Radius.circular(2.2))
  ..lineTo(8.1, 19.1)
  ..lineTo(4, 20)
  ..close()
  ..moveTo(13.8, 7)
  ..lineTo(17, 10.2);

Path _person() => Path()
  ..addOval(Rect.fromCircle(center: const Offset(12, 8), radius: 4))
  ..moveTo(4.5, 20)
  ..arcToPoint(const Offset(19.5, 20), radius: const Radius.circular(7.5));

Path _plus() => Path()
  ..moveTo(12, 5)
  ..lineTo(12, 19)
  ..moveTo(5, 12)
  ..lineTo(19, 12);

Path _refresh() => Path()
  ..moveTo(19.5, 10)
  ..arcToPoint(
    const Offset(5.2, 7.4),
    radius: const Radius.circular(8),
    clockwise: false,
  )
  ..lineTo(4, 9)
  ..moveTo(4, 4.5)
  ..lineTo(4, 9)
  ..lineTo(8.5, 9)
  ..moveTo(4.5, 14)
  ..arcToPoint(
    const Offset(18.8, 16.6),
    radius: const Radius.circular(8),
    clockwise: false,
  )
  ..lineTo(20, 15)
  ..moveTo(20, 19.5)
  ..lineTo(20, 15)
  ..lineTo(15.5, 15);

Path _search() => Path()
  ..moveTo(4.5, 11)
  ..arcToPoint(
    const Offset(17.5, 11),
    radius: const Radius.circular(6.5),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(4.5, 11),
    radius: const Radius.circular(6.5),
    largeArc: true,
    clockwise: false,
  )
  ..moveTo(15.8, 15.8)
  ..lineTo(20.5, 20.5);

Path _sliders() => Path()
  ..moveTo(4, 7.5)
  ..lineTo(12, 7.5)
  ..moveTo(17, 7.5)
  ..lineTo(20, 7.5)
  ..moveTo(12, 7.5)
  ..arcToPoint(
    const Offset(17, 7.5),
    radius: const Radius.circular(2.5),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(12, 7.5),
    radius: const Radius.circular(2.5),
    largeArc: true,
    clockwise: false,
  )
  ..moveTo(4, 16.5)
  ..lineTo(7, 16.5)
  ..moveTo(12, 16.5)
  ..lineTo(20, 16.5)
  ..moveTo(7, 16.5)
  ..arcToPoint(
    const Offset(12, 16.5),
    radius: const Radius.circular(2.5),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(7, 16.5),
    radius: const Radius.circular(2.5),
    largeArc: true,
    clockwise: false,
  );

Path _sun() => Path()
  ..moveTo(8, 12)
  ..arcToPoint(
    const Offset(16, 12),
    radius: const Radius.circular(4),
    largeArc: true,
    clockwise: false,
  )
  ..arcToPoint(
    const Offset(8, 12),
    radius: const Radius.circular(4),
    largeArc: true,
    clockwise: false,
  )
  ..moveTo(12, 2.8)
  ..lineTo(12, 4.8)
  ..moveTo(12, 19.2)
  ..lineTo(12, 21.2)
  ..moveTo(2.8, 12)
  ..lineTo(4.8, 12)
  ..moveTo(19.2, 12)
  ..lineTo(21.2, 12)
  ..moveTo(5.5, 5.5)
  ..lineTo(6.9, 6.9)
  ..moveTo(17.1, 17.1)
  ..lineTo(18.5, 18.5)
  ..moveTo(18.5, 5.5)
  ..lineTo(17.1, 6.9)
  ..moveTo(6.9, 17.1)
  ..lineTo(5.5, 18.5);

Path _trash() => Path()
  ..moveTo(4.5, 7)
  ..lineTo(19.5, 7)
  ..moveTo(9.5, 7)
  ..lineTo(9.5, 4.5)
  ..lineTo(14.5, 4.5)
  ..lineTo(14.5, 7)
  ..moveTo(6.3, 7)
  ..lineTo(7.2, 19.2)
  ..arcToPoint(
    const Offset(8.6, 20.5),
    radius: const Radius.circular(1.4),
    clockwise: false,
  )
  ..lineTo(15.4, 20.5)
  ..arcToPoint(
    const Offset(16.8, 19.2),
    radius: const Radius.circular(1.4),
    clockwise: false,
  )
  ..lineTo(17.7, 7)
  ..moveTo(10.2, 11)
  ..lineTo(10.2, 16.5)
  ..moveTo(13.8, 11)
  ..lineTo(13.8, 16.5);

Path _undo() => Path()
  ..moveTo(4, 9.5)
  ..lineTo(14.5, 9.5)
  ..arcToPoint(const Offset(14.5, 20), radius: const Radius.circular(5.25))
  ..lineTo(9, 20)
  ..moveTo(8, 5.5)
  ..lineTo(4, 9.5)
  ..lineTo(8, 13.5);

Path _x() => Path()
  ..moveTo(6.5, 6.5)
  ..lineTo(17.5, 17.5)
  ..moveTo(17.5, 6.5)
  ..lineTo(6.5, 17.5);
