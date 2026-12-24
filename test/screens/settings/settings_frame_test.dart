import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_sidebar.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/update_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel(MethodChannelMethods.channelName);

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    UpdateService().debugResetSettingsSnapshot();
    SharedPreferences.setMockInitialValues({});
    messenger().setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'checkAccessibilityPermissions' => true,
        'getAppVersion' => {'version': '1.2.3', 'build': '45'},
        _ => null,
      },
    );
  });

  tearDown(() {
    UpdateService().debugResetSettingsSnapshot();
    messenger().setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    ValueNotifier<SettingsSectionId>? section,
    Size size = const Size(980, 600),
  }) async {
    if (section != null) addTearDown(section.dispose);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: AppDefaults.menuFontSize),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SettingsScreen(section: section),
      ),
    );
    await tester.pumpAndSettle();
  }

  AppSettingsPage page(WidgetTester tester) =>
      tester.widget(find.byType(AppSettingsPage));

  /// How far the page has come in, from 0 to 1.
  double shown(WidgetTester tester) => tester
      .widget<Opacity>(
        find
            .descendant(
              of: find.byType(AppSettingsPage),
              matching: find.byType(Opacity),
            )
            .first,
      )
      .opacity;

  testWidgets('its owner opens another section and learns which one is open', (
    tester,
  ) async {
    final section = ValueNotifier(SettingsSectionId.shortcuts);
    await pumpSettings(tester, section: section);
    expect(page(tester).title, 'Shortcuts');

    section.value = SettingsSectionId.permissions;
    await tester.pumpAndSettle();
    expect(page(tester).title, 'Permissions');

    await tester.tap(find.byKey(const Key('settingsNav-about')));
    await tester.pumpAndSettle();
    expect(section.value, SettingsSectionId.about);
    expect(page(tester).title, 'About');
  });

  testWidgets('opens the AI provider when nobody owns the section', (
    tester,
  ) async {
    await pumpSettings(tester);

    expect(page(tester).title, 'AI Provider');

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('only a page that follows another one comes in with a movement', (
    tester,
  ) async {
    final section = ValueNotifier(SettingsSectionId.shortcuts);
    await pumpSettings(tester, section: section);
    expect(page(tester).isTurned, isFalse);

    section.value = SettingsSectionId.permissions;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(shown(tester), inExclusiveRange(0, 1));

    await tester.pumpAndSettle();
    expect(shown(tester), 1);
  });

  testWidgets('Tab goes down the whole list before it enters the page', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      section: ValueNotifier(SettingsSectionId.about),
    );
    final list = tester.getRect(find.byType(SettingsSidebar));

    final isInList = <bool>[];
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      isInList.add(
        list.contains(FocusManager.instance.primaryFocus!.rect.center),
      );
    }

    // The way back and nine sections come first.
    expect(isInList, [...List.filled(10, true), false, false]);
  });

  testWidgets('Tab goes from the end of a long page back to the list', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      section: ValueNotifier(SettingsSectionId.aiProvider),
    );
    final page = tester.getRect(find.byType(AppSettingsPage));

    final way = <FocusNode>[];
    late FocusNode focus;
    while (true) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      focus = FocusManager.instance.primaryFocus!;
      if (way.contains(focus)) break;
      way.add(focus);
    }

    final beginning = tester.getRect(find.byType(AppSettingsNote).first);
    expect(beginning.bottom, lessThan(0), reason: 'The page has scrolled.');
    expect(way.where((it) => page.contains(it.rect.center)), isNotEmpty);
    expect(focus, way.first);
  });

  testWidgets('every page starts at its top', (tester) async {
    final section = ValueNotifier(SettingsSectionId.about);
    // Too low for any page.
    await pumpSettings(tester, section: section, size: const Size(980, 200));
    ScrollPosition position() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(AppSettingsPage),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    position().jumpTo(40);
    await tester.pump();

    section.value = SettingsSectionId.shortcuts;
    await tester.pumpAndSettle();

    expect(position().pixels, 0);
  });

  testWidgets('the page of the updates shows the version of the app', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      section: ValueNotifier(SettingsSectionId.updates),
    );

    expect(page(tester).note, 'Version 1.2.3');
  });

  testWidgets('the controls of a page have the colour of its section', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      section: ValueNotifier(SettingsSectionId.shortcuts),
    );

    final context = tester.element(find.byType(AppSettingsPage));
    expect(AppHueScope.of(context), AppPalette.of(context).purple);
  });
}
