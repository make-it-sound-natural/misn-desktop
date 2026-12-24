import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';

import 'control_harness.dart';

void main() {
  const english = Locale('en');
  const arabic = Locale('ar');
  for (final (icon, locale, isMirrored) in [
    (AppIcons.arrowLeft, english, false),
    (AppIcons.arrowLeft, arabic, true),
    (AppIcons.gear, arabic, false),
  ]) {
    testWidgets('${icon.name} in $locale', (tester) async {
      await pumpControl(tester, AppIcon(icon), locale: locale);

      final mirror = paints
        ..scale()
        ..translate(x: 24)
        ..scale(x: -1);
      expect(
        find.descendant(
          of: find.byType(AppIcon),
          matching: find.byType(CustomPaint),
        ),
        isMirrored ? mirror : isNot(mirror),
      );
    });
  }

  for (final locale in [english, arabic]) {
    testWidgets('the head and the shaft of an arrow weigh the same on both '
        'sides in $locale', (tester) async {
      final picture = GlobalKey();
      await pumpControl(
        tester,
        RepaintBoundary(
          key: picture,
          child: const AppIcon(AppIcons.arrowLeft, size: 20, stroke: 2.2),
        ),
        locale: locale,
      );

      expect(await _middleOfInk(tester, picture), closeTo(10, 0.25));
    });
  }

  testWidgets('has a name only when it is given one', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(
      tester,
      const Row(
        children: [
          AppIcon(AppIcons.trash, semanticLabel: 'Delete'),
          AppIcon(AppIcons.pen),
        ],
      ),
    );

    expect(find.bySemanticsLabel('Delete'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('.')), findsOneWidget);
    semantics.dispose();
  });
}

/// How far the middle of all that is drawn in [picture] is from its left edge.
Future<double> _middleOfInk(WidgetTester tester, GlobalKey picture) async {
  const scale = 4;
  final boundary =
      picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final (width, pixels) = (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale.toDouble());
    final data = (await image.toByteData())!;
    final width = image.width;
    image.dispose();
    return (width, data);
  }))!;
  var ink = 0;
  var moment = 0.0;
  for (var i = 0; i < pixels.lengthInBytes ~/ 4; i++) {
    final alpha = pixels.getUint8(i * 4 + 3);
    ink += alpha;
    moment += alpha * (i % width + 0.5);
  }
  return moment / ink / scale;
}
