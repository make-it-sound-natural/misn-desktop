import 'package:flutter/material.dart';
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
