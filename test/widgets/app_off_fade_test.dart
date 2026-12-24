import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_off_fade.dart';

import 'control_harness.dart';

void main() {
  testWidgets('gets paler while the control is off', (tester) async {
    await pumpControl(tester, const _Control());
    expect(_opacity(tester), 1);

    await pumpControl(tester, const _Control(isOff: true));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0.45);

    await pumpControl(tester, const _Control());
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
  });

  for (final reducesMotion in [false, true]) {
    testWidgets('does not flicker when that is only for a moment '
        '(less motion: $reducesMotion)', (tester) async {
      await pumpControl(
        tester,
        const _Control(),
        reducesMotion: reducesMotion,
      );
      await pumpControl(
        tester,
        const _Control(isOff: true),
        reducesMotion: reducesMotion,
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_opacity(tester), 1);
      }

      await pumpControl(
        tester,
        const _Control(),
        reducesMotion: reducesMotion,
      );
      for (var i = 0; i < 12; i++) {
        expect(_opacity(tester), 1);
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
  }
}

double _opacity(WidgetTester tester) => tester
    .renderObject<RenderOpacity>(
      find.descendant(
        of: find.byType(_Control),
        matching: find.byType(Opacity),
      ),
    )
    .opacity;

class _Control extends StatelessWidget {
  const _Control({this.isOff = false});

  final bool isOff;

  @override
  Widget build(BuildContext context) =>
      AppOffFade(isOff: isOff, child: const SizedBox.square(dimension: 20));
}
