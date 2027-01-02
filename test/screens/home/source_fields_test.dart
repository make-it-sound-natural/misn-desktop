import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/screens/home/source_fields.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_support.dart';

void main() {
  const width = 1012.0; // 1000 for the fields and 12 for the splitter

  Future<void> pumpFields(
    WidgetTester tester, {
    String source = '',
    bool isReading = false,
    VoidCallback? onRestoreDraft,
  }) async {
    final text = TextEditingController(text: source);
    final contextText = TextEditingController();
    addTearDown(text.dispose);
    addTearDown(contextText.dispose);
    await pumpInApp(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: 320,
            child: SourceFields(
              source: text,
              contextText: contextText,
              isReading: isReading,
              onRestoreDraft: onRestoreDraft,
              replaceShortcut: AppDefaults.replaceShortcut,
              appendShortcut: AppDefaults.appendShortcut,
              onSourceChanged: () {},
              onContextChanged: () {},
              onClearContext: contextText.clear,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double sourceWidth(WidgetTester tester) =>
      tester.getSize(find.byKey(const Key('rewrite-source'))).width;

  Future<void> moveBorder(WidgetTester tester, double dx) async {
    final mouse = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('rewrite-splitter'))),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(Offset(dx / 2, 0));
    await mouse.moveBy(Offset(dx / 2, 0));
    await mouse.up();
    await tester.pumpAndSettle();
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('begin with more room for the text', (tester) async {
    await pumpFields(tester);

    expect(sourceWidth(tester), moreOrLessEquals(600));
    expect(find.textContaining('Select text and press'), findsWidgets);
  });

  /// It was kept while MISN rewrote, and the user has an own key now.
  testWidgets('offer a kept draft beside the context too', (tester) async {
    var restored = 0;
    await pumpFields(tester, source: 'text', onRestoreDraft: () => restored++);

    await tester.tap(find.text('Previous draft'));

    expect(restored, 1);
  });

  testWidgets('remember where the border was left', (tester) async {
    await pumpFields(tester);
    await moveBorder(tester, -100);
    final moved = sourceWidth(tester);
    expect(moved, moreOrLessEquals(500, epsilon: 1));

    final saved = await SettingsService().getSourceFieldShare();
    expect(saved, moreOrLessEquals(moved / 1000, epsilon: 0.001));

    await tester.pumpWidget(const SizedBox());
    await pumpFields(tester);
    expect(sourceWidth(tester), moreOrLessEquals(moved, epsilon: 1));
  });

  testWidgets('save the border only when it has come to rest', (tester) async {
    await pumpFields(tester);
    final before = await SettingsService().getSourceFieldShare();
    final mouse = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('rewrite-splitter'))),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(sourceWidth(tester), lessThan(550));
    expect(await SettingsService().getSourceFieldShare(), before);

    await mouse.up();
    await tester.pumpAndSettle();
    expect(await SettingsService().getSourceFieldShare(), lessThan(before));
  });

  testWidgets('keep a sensible width on both sides', (tester) async {
    await pumpFields(tester);
    await moveBorder(tester, -900);
    expect(
      sourceWidth(tester),
      moreOrLessEquals(1000 * AppDefaults.sourceFieldShareMin),
    );

    await moveBorder(tester, 900);
    expect(
      sourceWidth(tester),
      moreOrLessEquals(1000 * AppDefaults.sourceFieldShareMax),
    );
  });
}
