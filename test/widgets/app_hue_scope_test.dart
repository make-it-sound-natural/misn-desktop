import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

import 'control_harness.dart';

void main() {
  testWidgets('leaves its content alone until its colour changes', (
    tester,
  ) async {
    var builds = 0;
    var isBlue = true;
    late StateSetter setState;
    final content = Builder(
      builder: (context) {
        Theme.of(context);
        builds++;
        return const SizedBox();
      },
    );
    await pumpControl(
      tester,
      StatefulBuilder(
        builder: (context, setter) {
          setState = setter;
          final palette = AppPalette.of(context);
          return AppHueScope(
            hue: isBlue ? palette.blue : palette.green,
            child: content,
          );
        },
      ),
    );
    expect(builds, 1);

    setState(() {});
    await tester.pump();
    expect(builds, 1);

    setState(() => isBlue = false);
    await tester.pump();
    expect(builds, 2);
  });

  testWidgets('takes over what changes in the theme around it', (
    tester,
  ) async {
    late Color line;
    final content = Builder(
      builder: (context) {
        line = Theme.of(context).dividerColor;
        return const SizedBox();
      },
    );

    for (final color in const [Color(0xFF112233), Color(0xFF445566)]) {
      await pumpControl(
        tester,
        Builder(
          builder: (context) => Theme(
            data: Theme.of(context).copyWith(dividerColor: color),
            child: AppHueScope(
              hue: AppPalette.of(context).blue,
              child: content,
            ),
          ),
        ),
      );

      expect(line, color);
    }
  });
}
