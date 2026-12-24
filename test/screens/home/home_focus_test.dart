import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/auth_failure_panel.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_field.dart';
import 'package:make_it_sound_natural/screens/home/variant_card.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/widgets/app_splitter.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_support.dart';

/// Where the keyboard is on the main screen.
void main() {
  const source = Key('rewrite-source');
  const contextField = Key('rewrite-context');
  late FakeNative native;

  setUp(() {
    SharedPreferences.setMockInitialValues(readyPreferences);
    native = FakeNative();
  });

  Future<void> pumpHome(WidgetTester tester) async {
    await pumpInApp(tester, const HomeScreen());
    await tester.pumpAndSettle();
    addTearDown(dismissAppToast);
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key, platform: 'macos');
    await tester.pumpAndSettle();
  }

  Future<void> run(WidgetTester tester) async {
    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.enter,
    );
    await tester.pumpAndSettle();
  }

  /// What has the focus: the word on a button, or the kind of a control.
  String? focused(WidgetTester tester) {
    final context = FocusManager.instance.primaryFocus!.context;
    if (context == null) return null;
    final element = context as Element;
    bool isIn(Finder place) => find
        .ancestor(
          of: find.byElementPredicate((e) => e == element),
          matching: place,
        )
        .evaluate()
        .isNotEmpty;

    final field = isIn(find.byKey(source))
        ? 'source'
        : isIn(find.byKey(contextField))
        ? 'context'
        : null;
    if (isIn(find.byType(EditableText))) return field;
    if (isIn(find.byType(AppSplitter))) return 'border';
    if (isIn(find.byKey(const Key('rewrite-process')))) return 'run';
    final words = find
        .descendant(
          of: find.byElementPredicate((e) => e == element),
          matching: find.byType(Text),
        )
        .evaluate();
    if (words.length != 1) return null;
    final word = (words.single.widget as Text).data;
    return field == null ? word : '$word $field';
  }

  Future<void> tabTo(WidgetTester tester, String place) async {
    for (var i = 0; i < 40 && focused(tester) != place; i++) {
      await press(tester, LogicalKeyboardKey.tab);
    }
    expect(focused(tester), place);
  }

  CorrectionVariantKind? selected(WidgetTester tester) => tester
      .widgetList<VariantCard>(find.byType(VariantCard))
      .where((card) => card.isSelected)
      .firstOrNull
      ?.kind;

  void refuseKey() => native.generate = (_) async => throw PlatformException(
    code: 'API_ERROR',
    message: 'Wrong key',
    details: {
      'reason': 'auth',
      'provider': 'openrouter',
      'message': 'Wrong key',
    },
  );

  testWidgets('Tab goes through both fields before it goes on', (tester) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(contextField), 'two');
    await tester.enterText(find.byKey(source), 'one');
    await tester.pumpAndSettle();
    await tabTo(tester, 'Clear source');

    final order = <String?>[];
    for (var i = 0; i < 6; i++) {
      order.add(focused(tester));
      await press(tester, LogicalKeyboardKey.tab);
    }

    expect(order, [
      'Clear source',
      'source',
      'border',
      'Clear context',
      'context',
      'run',
    ]);
  });

  testWidgets('Tab takes the run button before the styles', (tester) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(source), 'one');
    await run(tester);
    await tabTo(tester, 'source');

    final order = <String?>[];
    for (var i = 0; i < 20; i++) {
      final card = FocusManager.instance.primaryFocus!.context!
          .findAncestorWidgetOfExactType<VariantCard>();
      final place = card?.kind.name ?? focused(tester);
      if (order.isEmpty || order.last != place) order.add(place);
      await press(tester, LogicalKeyboardKey.tab);
    }

    expect(order.take(8), [
      'source',
      'border',
      'context',
      'run',
      for (final kind in CorrectionVariantKind.values) kind.name,
    ]);
  });

  testWidgets('after Retry the arrows go from style to style', (tester) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(source), 'one');
    refuseKey();
    await run(tester);
    expect(find.byType(AuthFailurePanel), findsOneWidget);

    await tabTo(tester, 'Retry');
    native.generate = (text) async => markedVariants(text);
    await press(tester, LogicalKeyboardKey.enter);
    expect(selected(tester), CorrectionVariantKind.balanced);
    expect(focused(tester), isNot('context'));

    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(selected(tester), CorrectionVariantKind.casual);
  });

  testWidgets('a card that goes does not send it into a field', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(source), 'one');
    await run(tester);
    await tabTo(tester, 'Apply');
    refuseKey();
    await run(tester);

    expect(find.byType(AuthFailurePanel), findsOneWidget);
    expect(focused(tester), isNot(anyOf('source', 'context')));
  });

  testWidgets('a field keeps it when a card goes', (tester) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(source), 'one');
    await run(tester);
    refuseKey();
    await run(tester);

    expect(find.byType(AuthFailurePanel), findsOneWidget);
    expect(focused(tester), 'source');
    expect(find.byType(RewriteField), findsNWidgets(2));
  });
}
