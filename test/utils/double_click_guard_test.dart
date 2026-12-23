import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';

import '../widgets/control_harness.dart';
import '../widgets/dialog_harness.dart';

void main() {
  /// How often the button of the page was clicked, and that of the dialog.
  late int opened;
  late int clicked;

  setUp(() => opened = clicked = 0);

  final dialog = find.text('dialog');

  /// Shows a page with a button in the middle, and returns its place. It opens
  /// a dialog with a button at [alignment], which [closes] the dialog.
  Future<Offset> pumpPage(
    WidgetTester tester, {
    Alignment alignment = Alignment.center,
    bool closes = true,
  }) async {
    await pumpDialogPage(
      tester,
      onOpen: (context) {
        opened++;
        unawaited(
          showAppDialog<void>(
            context: context,
            builder: (context) => Align(
              alignment: alignment,
              child: TextButton(
                onPressed: () {
                  clicked++;
                  if (closes) Navigator.of(context).pop();
                },
                child: const Text('dialog'),
              ),
            ),
          ),
        );
      },
    );
    return tester.getCenter(find.text('open'));
  }

  /// Opens the dialog and waits until everybody has seen it.
  Future<void> openDialog(WidgetTester tester, Offset button) async {
    await clickQuickly(tester, button, times: 1);
    await tester.pump(const Duration(seconds: 1));
    expect(dialog, findsOneWidget);
  }

  for (final times in [2, 3]) {
    testWidgets('$times quick clicks open a dialog and press nothing in it', (
      tester,
    ) async {
      final middle = await pumpPage(tester);
      await clickQuickly(tester, middle, times: times);
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(clicked, 0);
    });

    testWidgets('$times quick clicks do not close what the first one opens', (
      tester,
    ) async {
      final middle = await pumpPage(tester, alignment: Alignment.topLeft);
      await clickQuickly(tester, middle, times: times);
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(opened, 1);
    });

    testWidgets('$times quick clicks close a dialog, and the page gets none', (
      tester,
    ) async {
      final middle = await pumpPage(tester);
      await openDialog(tester, middle);
      await clickQuickly(tester, middle, times: times);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect((opened, clicked), (1, 1));
    });

    testWidgets('$times quick clicks beside a dialog only close it', (
      tester,
    ) async {
      final middle = await pumpPage(tester, alignment: Alignment.topLeft);
      await openDialog(tester, middle);
      await clickQuickly(tester, middle, times: times);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(opened, 1);
    });
  }

  testWidgets('a click that comes later counts', (tester) async {
    final middle = await pumpPage(tester);
    await clickQuickly(tester, middle, gap: const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect((opened, clicked), (1, 1));
  });

  testWidgets('a quick click somewhere else counts', (tester) async {
    final middle = await pumpPage(tester, alignment: Alignment.topLeft);
    await clickQuickly(tester, middle, times: 1);
    await clickQuickly(tester, tester.getCenter(dialog), times: 1);
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect((opened, clicked), (1, 1));
  });

  testWidgets('both clicks count when no dialog comes or goes', (tester) async {
    final middle = await pumpPage(tester, closes: false);
    await openDialog(tester, middle);
    await clickQuickly(tester, middle);

    expect(clicked, 2);
  });
}
