import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/home_header.dart';
import 'package:make_it_sound_natural/screens/home/setup_bar.dart';

import 'home_test_support.dart';

void main() {
  Future<List<Object>> pumpHeader(
    WidgetTester tester, {
    TextDirection? textDirection,
  }) async {
    final calls = <Object>[];
    await pumpInApp(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: HomeHeader(
            defaultVariant: CorrectionVariantKind.balanced,
            onDefaultVariantChanged: calls.add,
            onOpenSettings: () => calls.add('settings'),
          ),
        ),
      ),
      size: const Size(980, 600),
      textDirection: textDirection,
    );
    return calls;
  }

  group('HomeHeader', () {
    testWidgets('chooses the style that the shortcut pastes', (tester) async {
      final calls = await pumpHeader(tester);

      await tester.tap(find.byKey(const Key('rewrite-auto-apply')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Formal').last);
      await tester.pumpAndSettle();

      expect(calls, [CorrectionVariantKind.formal]);
    });

    testWidgets('opens the settings', (tester) async {
      final calls = await pumpHeader(tester);

      await tester.tap(find.byTooltip('Settings'));

      expect(calls, ['settings']);
    });

    testWidgets('leaves the lights of the window free in every language', (
      tester,
    ) async {
      final header = find.byType(HomeHeader);
      for (final direction in TextDirection.values) {
        await pumpHeader(tester, textDirection: direction);

        final controls = [
          find.byType(Text),
          find.byType(IconButton),
          find.byKey(const Key('rewrite-auto-apply')),
        ];
        for (final control in controls) {
          for (final element in control.evaluate()) {
            final box = element.renderObject! as RenderBox;
            expect(
              box.localToGlobal(Offset.zero).dx,
              greaterThanOrEqualTo(88),
              reason: '$direction $element',
            );
          }
        }
        expect(tester.getSize(header).height, 56);
      }
    });
  });

  testWidgets('SetupBar leads to the provider and can be closed', (
    tester,
  ) async {
    final calls = <String>[];
    await pumpInApp(
      tester,
      Scaffold(
        body: SetupBar(
          onConfigure: () => calls.add('configure'),
          onDismiss: () => calls.add('dismiss'),
        ),
      ),
    );

    await tester.tap(find.text('Configure'));
    await tester.tap(find.byTooltip('Close'));

    expect(calls, ['configure', 'dismiss']);
  });
}
