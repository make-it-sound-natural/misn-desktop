import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_overhang.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';

import 'control_harness.dart';

void main() {
  final clicked = <String>[];

  Widget button(String name) => SizedBox(
    height: 40,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => clicked.add(name),
      child: Text(name),
    ),
  );

  /// A page with a column from 230 to 950.
  Future<void> pumpPage(WidgetTester tester) async {
    clicked.clear();
    await pumpControl(
      tester,
      AppSettingsPage(
        title: 'Language',
        children: [
          button('as wide as the column'),
          AppOverhang(
            child: Row(
              children: [
                Expanded(child: button('start')),
                SizedBox(width: 60, child: button('end')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> tapAt(WidgetTester tester, double x, {required String row}) =>
      tester.tapAt(Offset(x, tester.getCenter(find.text(row)).dy));

  testWidgets('a row reaches over both sides and takes its own height', (
    tester,
  ) async {
    await pumpPage(tester);

    final row = tester.getRect(find.byType(Row));
    expect((row.left, row.right), (230 - 12, 950 + 12));
    expect(row.height, 40);
    expect(tester.getSize(find.byType(AppOverhang)), const Size(720, 40));
  });

  testWidgets('it takes a click beside the column', (tester) async {
    await pumpPage(tester);

    await tapAt(tester, 230 - 11, row: 'start');
    await tapAt(tester, 950 + 11, row: 'end');
    await tapAt(tester, 949, row: 'end');

    expect(clicked, ['start', 'end', 'end']);
  });

  testWidgets('nothing else does', (tester) async {
    await pumpPage(tester);

    await tapAt(tester, 230 - 13, row: 'start');
    await tapAt(tester, 950 + 13, row: 'end');
    await tapAt(tester, 230 - 1, row: 'as wide as the column');
    await tapAt(tester, 950 + 1, row: 'as wide as the column');
    expect(clicked, isEmpty);

    await tapAt(tester, 230, row: 'as wide as the column');
    expect(clicked, ['as wide as the column']);
  });
}
