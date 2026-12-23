import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/settings/settings_switch_row.dart';

import '../../widgets/control_harness.dart';

void main() {
  final row = find.byType(SettingsSwitchRow);

  Future<Rect> placeOf(
    WidgetTester tester,
    String part, {
    required bool? isOn,
    double menuFontSize = 14,
  }) async {
    await pumpControl(
      tester,
      SizedBox(
        width: 700,
        child: SettingsSwitchRow(
          id: 'sound',
          name: 'Sound',
          note: 'Plays a sound',
          isOn: isOn,
          onChanged: (_) {},
        ),
      ),
      menuFontSize: menuFontSize,
    );
    await tester.pumpAndSettle();
    return tester.getRect(find.byKey(Key('sound-$part')));
  }

  for (final (menuFontSize, height) in [(14.0, 2.75), (20.0, 3.5)]) {
    testWidgets('the switch is a little above the middle at $menuFontSize', (
      tester,
    ) async {
      final place = await placeOf(
        tester,
        'switch',
        isOn: true,
        menuFontSize: menuFontSize,
      );

      expect(
        tester.getCenter(row).dy - place.center.dy,
        moreOrLessEquals(height, epsilon: 0.6),
      );
    });
  }

  testWidgets('its place is empty until the setting is known', (tester) async {
    final empty = await placeOf(tester, 'placeholder', isOn: null);
    expect(find.byKey(const Key('sound-switch')), findsNothing);
    final rowBefore = tester.getRect(row);

    expect(await placeOf(tester, 'switch', isOn: false), empty);
    expect(tester.getRect(row), rowBefore);
  });
}
