import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/settings/settings_reset_row.dart';

import '../../widgets/control_harness.dart';

void main() {
  final row = find.byType(SettingsResetRow);
  final button = find.byKey(const Key('sound-reset'));

  Future<int Function()> pumpRow(
    WidgetTester tester, {
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    var resets = 0;
    await pumpControl(
      tester,
      Directionality(
        textDirection: textDirection,
        child: SizedBox(
          width: 700,
          child: SettingsResetRow(
            id: 'sound',
            label: 'Reset the sound',
            onReset: () => resets++,
          ),
        ),
      ),
    );
    return () => resets;
  }

  testWidgets('its button puts the settings back', (tester) async {
    final resets = await pumpRow(tester);

    await tester.tap(find.text('Reset the sound'));
    expect(resets(), 1);
    expect(tester.widget(button), isA<OutlinedButton>());
  });

  testWidgets('the button is as wide as its words, where a line starts', (
    tester,
  ) async {
    await pumpRow(tester);
    expect(tester.getRect(row).width, 700);
    expect(tester.getRect(button).width, lessThan(350));
    expect(tester.getRect(button).left, tester.getRect(row).left);

    await pumpRow(tester, textDirection: TextDirection.rtl);
    expect(tester.getRect(button).right, tester.getRect(row).right);
  });
}
