import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/target_profile_row.dart';

import '../services/saved_target_profiles.dart';
import 'control_harness.dart';

void main() {
  final french = TargetProfileService.builtInProfiles.firstWhere(
    (profile) => profile.id == 'french',
  );
  final own = ownProfile('own', name: 'Support voice');

  late List<String> log;
  setUp(() => log = []);

  Future<void> pumpRow(
    WidgetTester tester,
    TargetProfile profile, {
    bool isChosen = false,
    Locale locale = const Locale('en'),
    double width = 600,
    double menuFontSize = 14,
  }) => pumpControl(
    tester,
    SizedBox(
      width: width,
      child: TargetProfileRow(
        profile: profile,
        isChosen: isChosen,
        onChoose: (profile) => log.add('choose ${profile.id}'),
        onEdit: (profile) => log.add('edit ${profile.id}'),
        onDelete: (profile) => log.add('delete ${profile.id}'),
      ),
    ),
    locale: locale,
    menuFontSize: menuFontSize,
  );

  Finder icon(AppIcons icon) => find.byWidgetPredicate(
    (widget) => widget is AppIcon && widget.icon == icon,
  );

  testWidgets('a click on it chooses, the buttons do what they say', (
    tester,
  ) async {
    await pumpRow(tester, own);

    await tester.tap(find.text('Support voice'));
    await tester.tap(find.text('Warm and short.'));
    await tester.tap(find.byTooltip('Edit'));
    await tester.tap(find.byTooltip('Delete'));

    expect(log, ['choose own', 'choose own', 'edit own', 'delete own']);
  });

  testWidgets('a language of the app can only be chosen', (tester) async {
    await pumpRow(tester, french);

    expect(find.byType(IconButton), findsNothing);
    await tester.tap(find.text('French'));
    expect(log, ['choose french']);
  });

  testWidgets('only the chosen one has a check mark', (tester) async {
    await pumpRow(tester, own);
    expect(icon(AppIcons.check), findsNothing);
    final name = tester.getRect(find.text('Support voice'));

    await pumpRow(tester, own, isChosen: true);
    expect(icon(AppIcons.check), findsOneWidget);
    expect(tester.getRect(find.text('Support voice')), name);
  });

  testWidgets('one line of words stands in the middle of the row', (
    tester,
  ) async {
    await pumpRow(tester, french);

    final row = tester.getRect(find.byType(TargetProfileRow));
    expect(row.height, 44);
    expect(tester.getCenter(find.text('French')).dy, row.center.dy);
  });

  testWidgets('it says what the language of the app calls the profile', (
    tester,
  ) async {
    await pumpRow(tester, french, locale: const Locale('ru'));
    expect(find.text('французский'), findsOneWidget);

    await pumpRow(tester, french);
    expect(find.byType(Text), findsOneWidget, reason: 'French is enough');
  });

  testWidgets('it shows the start of a long instruction as one text', (
    tester,
  ) async {
    await pumpRow(
      tester,
      ownProfile('own', instruction: ' Short.\n\n\tKind.  ${'👩‍👧 x ' * 200}'),
    );

    final shown = tester.widget<Text>(find.textContaining('Short.')).data!;
    expect(shown, startsWith('Short. Kind. 👩‍👧 x 👩‍👧 x '));
    expect(shown, endsWith('…'));
    expect(shown.characters.length, lessThanOrEqualTo(201));
  });

  testWidgets('an instruction reads in its own direction beside the name', (
    tester,
  ) async {
    const arabic = 'اكتب بالعربية.';
    await pumpRow(tester, ownProfile('own', instruction: arabic));
    final inEnglish = find.text(arabic);
    expect(Directionality.of(tester.element(inEnglish)), TextDirection.rtl);
    expect(tester.widget<Text>(inEnglish).textAlign, TextAlign.left);

    await pumpRow(tester, own, locale: const Locale('ar'));
    final inArabic = find.text('Warm and short.');
    expect(Directionality.of(tester.element(inArabic)), TextDirection.ltr);
    expect(tester.widget<Text>(inArabic).textAlign, TextAlign.right);
    expect(
      tester.getRect(inArabic).right,
      lessThan(tester.getRect(find.text('Support voice')).left),
    );
  });

  testWidgets('without room for two columns the words stand below the name', (
    tester,
  ) async {
    Future<(Rect, Rect)> textsAt(double width) async {
      await pumpRow(tester, own, width: width, menuFontSize: 20);
      return (
        tester.getRect(find.text('Support voice')),
        tester.getRect(find.text('Warm and short.')),
      );
    }

    // The page in a window of 980 points, and in the smallest one.
    final (wideName, wideWords) = await textsAt(693);
    expect(wideWords.left, wideName.left + 184 * 20 / 14 + 10);
    expect(wideWords.top, lessThan(wideName.bottom));
    final (narrowName, narrowWords) = await textsAt(512);
    expect(narrowWords.left, narrowName.left);
    expect(narrowWords.top, narrowName.bottom);
  });

  testWidgets('a word that is wider than its place breaks', (tester) async {
    await pumpRow(
      tester,
      ownProfile('own', name: 'n' * 300, instruction: 'i' * 300),
      width: 500,
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text('n' * 300)).right,
      lessThan(tester.getRect(find.text('${'i' * 200}…')).left),
    );
  });

  testWidgets('the keyboard reaches all three parts', (tester) async {
    await pumpRow(tester, own);

    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.enter,
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
      await tester.sendKeyEvent(key, platform: 'macos');
      await tester.pump();
    }

    expect(log, ['choose own', 'edit own', 'delete own']);
  });

  testWidgets('a screen reader hears one choice with name and explanation', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpRow(tester, own, isChosen: true);

    expect(
      tester.getSemantics(find.text('Support voice')),
      containsSemantics(
        label: 'Support voice\nWarm and short.',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
        isFocusable: true,
      ),
    );
    semantics.dispose();
  });
}
