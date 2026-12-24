import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_sidebar.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

void main() {
  late SettingsStatus status;

  setUp(() => status = SettingsStatus());
  tearDown(() => status.dispose());

  Future<List<Object>> pumpSidebar(
    WidgetTester tester, {
    SettingsSectionId selected = SettingsSectionId.aiProvider,
    double menuFontSize = 14,
    Locale locale = const Locale('en'),
    bool settles = true,
  }) async {
    final calls = <Object>[];
    await tester.binding.setSurfaceSize(const Size(980, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: menuFontSize),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          alignment: Alignment.topLeft,
          child: SettingsStatusScope(
            status: status,
            child: SettingsSidebar(
              selected: selected,
              onSelected: calls.add,
              onClose: () => calls.add('closed'),
            ),
          ),
        ),
      ),
    );
    if (settles) await tester.pumpAndSettle();
    return calls;
  }

  Finder entry(String name) => find.byKey(Key('settingsNav-$name'));

  /// The part of the list that the coloured pill covers.
  Rect pill(WidgetTester tester) {
    final clip = find.byType(ClipRRect);
    final widget = tester.widget<ClipRRect>(clip);
    final box = tester.renderObject<RenderBox>(clip);
    return widget.clipper!
        .getClip(box.size)
        .outerRect
        .shift(box.localToGlobal(Offset.zero));
  }

  /// What one sees at [place].
  Future<Color> colorAt(WidgetTester tester, Offset place) async {
    RenderObject? page = tester.renderObject(find.byType(SettingsSidebar));
    while (page is! RenderRepaintBoundary) {
      page = page!.parent;
    }
    final boundary = page;
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final pixels = (await image.toByteData())!;
      final at = (place.dy.floor() * image.width + place.dx.floor()) * 4;
      image.dispose();
      final [red, green, blue, alpha] = [
        for (var i = 0; i < 4; i++) pixels.getUint8(at + i),
      ];
      return Color.fromARGB(alpha, red, green, blue);
    }))!;
  }

  testWidgets('every section stands there once', (tester) async {
    await pumpSidebar(tester);

    for (final section in SettingsSectionId.values) {
      expect(entry(section.name), findsOneWidget);
    }
    expect(find.text('Permissions'), findsOneWidget);
  });

  testWidgets('every sign stands in the middle of one column', (tester) async {
    await pumpSidebar(tester);

    double middleOf(Type sign) => tester.getCenter(find.byType(sign).first).dx;

    expect(middleOf(ToneWave), middleOf(AppIcon));
    expect(middleOf(AppMark), middleOf(AppIcon));
  });

  testWidgets('opens a section and goes back', (tester) async {
    final calls = await pumpSidebar(tester);

    await tester.tap(entry('updates'));
    await tester.tap(find.text('Rewrite'));

    expect(calls, [SettingsSectionId.updates, 'closed']);
  });

  testWidgets('the pill slides to the open section', (tester) async {
    await pumpSidebar(tester);
    final first = tester.getRect(entry('aiProvider'));
    expect(pill(tester), first);

    await pumpSidebar(
      tester,
      selected: SettingsSectionId.language,
      settles: false,
    );
    await tester.pump(AppMotion.move ~/ 2);
    final last = tester.getRect(entry('language'));
    expect(
      pill(tester).top,
      allOf(greaterThan(first.top + 5), lessThan(last.top - 5)),
    );

    await tester.pumpAndSettle();
    expect(pill(tester), last);
  });

  testWidgets('screen readers hear what is wrong in a section', (tester) async {
    final semantics = tester.ensureSemantics();
    status
      ..aiProviderProblem = AiProviderProblem.keyMissing
      ..hasAccess = false;
    await pumpSidebar(tester);

    expect(
      tester.getSemantics(entry('aiProvider')),
      containsSemantics(
        label: 'AI Provider\nNo API key',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(entry('permissions')),
      containsSemantics(
        label: 'Permissions\nAccessibility Required',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: false,
      ),
    );
    expect(
      tester.getSemantics(entry('writing')),
      containsSemantics(label: 'Writing'),
    );
    semantics.dispose();
  });

  testWidgets('no answer about Accessibility is not a missing permission', (
    tester,
  ) async {
    await pumpSidebar(tester);

    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets('writing has the colour of the default style', (tester) async {
    status.defaultVariant = CorrectionVariantKind.concise;
    await pumpSidebar(tester, selected: SettingsSectionId.writing);

    final fills = tester
        .widgetList<ColoredBox>(
          find.descendant(
            of: find.byType(ClipRRect),
            matching: find.byType(ColoredBox),
          ),
        )
        .toList();
    expect(
      fills[SettingsSectionId.writing.index].color,
      AppPalette.light.green.solid,
    );
  });

  testWidgets('the keyboard goes on from the open section', (tester) async {
    InputModality.ensureListening();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    final calls = await pumpSidebar(
      tester,
      selected: SettingsSectionId.shortcuts,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(calls, [SettingsSectionId.permissions]);
  });

  testWidgets('the pill cuts nothing off the ring beside it', (tester) async {
    InputModality.ensureListening();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pumpSidebar(tester, selected: SettingsSectionId.writing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final ink = AppPalette.light.ink;
    final place = tester.getRect(entry('language'));
    const toRing = Offset(0, 4);

    expect(await colorAt(tester, place.topCenter - toRing), ink);
    expect(pill(tester).bottom, greaterThan(place.top - toRing.dy));

    await pumpSidebar(tester, selected: SettingsSectionId.shortcuts);
    expect(await colorAt(tester, place.bottomCenter + toRing), ink);
    expect(pill(tester).top, lessThan(place.bottom + toRing.dy));
  });

  testWidgets('a press on the open section takes its ring away', (
    tester,
  ) async {
    InputModality.ensureListening();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pumpSidebar(tester, selected: SettingsSectionId.writing);
    final ink = AppPalette.light.ink;
    final place = tester.getRect(entry('writing'));
    final onRing = place.topCenter - const Offset(0, 4);
    expect(await colorAt(tester, onRing), ink);

    final press = await tester.startGesture(place.center);
    await tester.pump();
    expect(await colorAt(tester, onRing), isNot(ink));

    await press.up();
    await tester.pumpAndSettle();
    expect(await colorAt(tester, onRing), isNot(ink));
  });

  testWidgets('the keyboard also goes on after ⌘,', (tester) async {
    InputModality.ensureListening();
    await tester.tapAt(const Offset(10, 10));
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.metaLeft,
      platform: 'macos',
    );
    final calls = await pumpSidebar(
      tester,
      selected: SettingsSectionId.shortcuts,
    );
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.metaLeft,
      platform: 'macos',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);

    expect(calls, [SettingsSectionId.permissions]);
  });

  for (final locale in const [Locale('de'), Locale('ar')]) {
    testWidgets('long names in a large font fit in $locale', (tester) async {
      status.aiProviderProblem = AiProviderProblem.keyMissing;
      await pumpSidebar(tester, menuFontSize: 20, locale: locale);

      expect(tester.takeException(), isNull);
      final list = tester.getRect(find.byType(SettingsSidebar));
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final rect = tester.getRect(find.byWidget(text));
        expect(list.contains(rect.topLeft), isTrue);
        expect(list.contains(rect.bottomRight), isTrue);
      }
    });
  }
}
