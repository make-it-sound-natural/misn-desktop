import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/target_profile_row.dart';

import '../../services/native_side_stub.dart';
import '../../services/saved_target_profiles.dart';
import '../../widgets/control_harness.dart';

void main() {
  final first = ownProfile('first');
  final second = ownProfile('second');

  final findButton = find.byKey(const Key('targetProfilePickerButton'));
  final add = find.byKey(const Key('newTargetProfileButton'));
  final name = find.byKey(const Key('targetProfileNameField'));
  final instruction = find.byKey(const Key('targetProfileInstructionField'));

  late NativeSideStub native;
  late ValueNotifier<SettingsSectionId> section;

  setUp(() {
    native = NativeSideStub();
    section = ValueNotifier(SettingsSectionId.language);
    addTearDown(section.dispose);
    addTearDown(dismissAppToast);
    saveTargetProfiles([first, second], chosen: 'first');
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    Size window = const Size(1180, 900),
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    bool reducesMotion = false,
  }) async {
    await pumpControl(
      tester,
      SettingsScreen(section: section),
      window: window,
      locale: locale,
      menuFontSize: menuFontSize,
      reducesMotion: reducesMotion,
    );
    await tester.pumpAndSettle();
  }

  Finder rowOf(String name) => find.ancestor(
    of: find.text(name),
    matching: find.byType(TargetProfileRow),
  );
  Finder inRowOf(String name, Finder what) =>
      find.descendant(of: rowOf(name), matching: what);
  Finder inDialog(Finder what) =>
      find.descendant(of: find.byType(Dialog), matching: what);

  Future<void> click(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  /// The names in the list, from top to bottom.
  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<TargetProfileRow>(
      find.byType(TargetProfileRow),
    ))
      row.profile.name,
  ];

  /// What the page says is in use: at the top, and with a check mark.
  void expectInUse(WidgetTester tester, String name) {
    expect(
      find.descendant(
        of: find.byKey(const Key('targetProfileSettingsRow')),
        matching: find.text(name),
      ),
      findsOneWidget,
    );
    final marked = tester
        .widgetList<TargetProfileRow>(find.byType(TargetProfileRow))
        .where((row) => row.isChosen);
    expect(marked.single.profile.name, name);
  }

  /// The instructions that the native side has got since the last call.
  List<Object?> takeSent() {
    final sent = [
      for (final arguments in native.argumentsOf(
        MethodChannelMethods.setTargetProfile,
      ))
        (arguments! as Map)['instruction'],
    ];
    native.calls.clear();
    return sent;
  }

  Future<String?> savedChoice() async =>
      (await TargetProfileService().getSelectedProfile())?.id;

  testWidgets('it lists the own profiles before the languages', (tester) async {
    await pumpPage(tester);

    expect(names(tester), [
      'Profile first',
      'Profile second',
      for (final profile in TargetProfileService.builtInProfiles) profile.name,
    ]);
    expectInUse(tester, 'Profile first');
  });

  testWidgets('a click on a language uses it', (tester) async {
    await pumpPage(tester);
    takeSent();

    await click(tester, rowOf('French'));

    expectInUse(tester, 'French');
    expect(await savedChoice(), 'french');
    expect(takeSent(), [
      (await TargetProfileService().getProfileById('french'))!.instruction,
    ]);
    expect(appToastMessage.value, 'Target profile saved');
    expect(
      tester.widget<AppToast>(find.byType(AppToast)).kind,
      AppToastKind.success,
    );
  });

  testWidgets('a new profile is used at once', (tester) async {
    await pumpPage(tester);
    takeSent();

    await click(tester, add);
    await tester.enterText(name, 'Letters');
    await tester.enterText(instruction, 'Formal.');
    await tester.pumpAndSettle();
    await click(tester, find.text('Save'));

    expectInUse(tester, 'Letters');
    expect(names(tester).take(3), [
      'Profile first',
      'Profile second',
      'Letters',
    ]);
    expect(takeSent(), ['Formal.']);
    expect(appToastMessage.value, 'Target profile saved');
    expect(
      tester.widget<AppToast>(find.byType(AppToast)).kind,
      AppToastKind.success,
    );
  });

  group('a change', () {
    Future<void> edit(WidgetTester tester, Finder pen) async {
      await click(tester, pen);
      await tester.enterText(name, 'Letters');
      await tester.enterText(instruction, 'Formal.');
      await tester.pumpAndSettle();
      await click(tester, find.text('Save'));
    }

    testWidgets('of the profile in use reaches the next rewrite', (
      tester,
    ) async {
      await pumpPage(tester);
      takeSent();
      await edit(tester, inRowOf('Profile first', find.byTooltip('Edit')));

      expectInUse(tester, 'Letters');
      expect(takeSent(), ['Formal.']);
      expect(appToastMessage.value, 'Target profile saved');
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
    });

    testWidgets('of another one leaves the choice alone', (tester) async {
      await pumpPage(tester);
      takeSent();
      await edit(tester, inRowOf('Profile second', find.byTooltip('Edit')));

      expectInUse(tester, 'Profile first');
      expect(names(tester).take(2), ['Profile first', 'Letters']);
      expect(takeSent(), isEmpty);
      expect(appToastMessage.value, 'Target profile saved');
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
    });

    testWidgets('in the picker is there on the page behind it', (tester) async {
      await pumpPage(tester);
      await click(tester, findButton);
      takeSent();
      await edit(
        tester,
        inDialog(inRowOf('Profile second', find.byTooltip('Edit'))),
      );
      expect(find.byType(Dialog), findsOneWidget);

      await click(tester, find.text('Cancel'));

      expectInUse(tester, 'Profile first');
      expect(names(tester).take(2), ['Profile first', 'Letters']);
      expect(takeSent(), isEmpty);
    });
  });

  group('deleting', () {
    Future<void> delete(WidgetTester tester, Finder bin) async {
      await click(tester, bin);
      await click(tester, inDialog(find.text('Delete')));
    }

    testWidgets('the profile in use goes back to the default', (tester) async {
      await pumpPage(tester);
      takeSent();
      await delete(tester, inRowOf('Profile first', find.byTooltip('Delete')));

      expectInUse(tester, 'American English');
      expect(names(tester), isNot(contains('Profile first')));
      expect(await savedChoice(), 'americanEnglish');
      expect(takeSent(), ['Rewrite in natural American English.']);
      expect(
        appToastMessage.value,
        'Profile deleted. Target profile reset to default',
      );
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
    });

    testWidgets('another one leaves the choice alone', (tester) async {
      await pumpPage(tester);
      takeSent();
      await delete(tester, inRowOf('Profile second', find.byTooltip('Delete')));

      expectInUse(tester, 'Profile first');
      expect(names(tester), isNot(contains('Profile second')));
      expect(takeSent(), isEmpty);
      expect(appToastMessage.value, 'Profile deleted');
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
    });

    testWidgets('the one in use from the picker says it once', (tester) async {
      await pumpPage(tester);
      await click(tester, findButton);
      takeSent();
      final messages = <String>[];
      void listen() => messages.add('${appToastMessage.value}');
      appToastMessage.addListener(listen);
      addTearDown(() => appToastMessage.removeListener(listen));
      await delete(
        tester,
        inDialog(inRowOf('Profile first', find.byTooltip('Delete'))),
      );

      expect(find.byType(Dialog), findsNothing);
      expectInUse(tester, 'American English');
      expect(takeSent(), ['Rewrite in natural American English.']);
      expect(messages, ['Profile deleted. Target profile reset to default']);
    });

    testWidgets('keeps the keyboard at its place', (tester) async {
      await pumpPage(tester);
      final bin = inRowOf('Profile first', find.byType(IconButton)).last;
      final icon = tester.element(
        find.descendant(of: bin, matching: find.byType(MouseRegion)).last,
      );
      Focus.of(icon).requestFocus();
      await tester.pump();
      for (final key in [
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.enter,
      ]) {
        await tester.sendKeyEvent(key, platform: 'macos');
        await tester.pumpAndSettle();
      }
      expect(names(tester), isNot(contains('Profile first')));

      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        focused.findAncestorWidgetOfExactType<TargetProfileRow>()?.profile.name,
        'Profile second',
      );
    });
  });

  group('a choice counts when the page is gone', () {
    testWidgets('before the native side has answered', (tester) async {
      await pumpPage(tester);
      takeSent();
      final answer = Completer<void>();
      native.answers[MethodChannelMethods.setTargetProfile] = () =>
          answer.future;

      await tester.tap(rowOf('French'));
      section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();
      answer.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(await savedChoice(), 'french');
      expect(takeSent(), hasLength(1));
      expect(appToastMessage.value, isNull);
    });

    testWidgets('while the picker is open', (tester) async {
      await pumpPage(tester);
      await click(tester, findButton);
      takeSent();

      section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();
      await click(tester, find.text('French'));

      expect(tester.takeException(), isNull);
      expect(await savedChoice(), 'french');
      expect(takeSent(), hasLength(1));
    });
  });

  testWidgets('the last of several quick clicks counts', (tester) async {
    await pumpPage(tester);
    takeSent();

    for (final name in ['French', 'German', 'Spanish']) {
      await tester.tap(rowOf(name));
    }
    await tester.pumpAndSettle();

    expectInUse(tester, 'Spanish');
    expect(await savedChoice(), 'spanish');
    expect(
      takeSent().last,
      (await TargetProfileService().getProfileById('spanish'))!.instruction,
    );
  });

  group('a double click does no more than one click', () {
    final pen = inRowOf('Profile second', find.byTooltip('Edit'));
    final bin = inRowOf('Profile second', find.byTooltip('Delete'));

    for (final (button, target) in [
      ('Find', findButton),
      ('Add Custom', add),
      ('a pen', pen),
      ('a bin', bin),
    ]) {
      testWidgets('on $button, which opens a dialog', (tester) async {
        await pumpPage(tester);
        await clickQuickly(tester, tester.getCenter(target));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsOneWidget);
        expect(await savedChoice(), 'first');
      });
    }

    for (final (button, opener, inUse) in [
      ('Save', add, 'Letters'),
      ('Cancel', add, 'Profile first'),
      ('Delete', bin, 'Profile first'),
    ]) {
      testWidgets('on $button, which closes a dialog', (tester) async {
        await pumpPage(tester);
        await click(tester, opener);
        if (opener == add) {
          await tester.enterText(name, 'Letters');
          await tester.enterText(instruction, 'Formal.');
          await tester.pumpAndSettle();
        }
        final target = inDialog(find.text(button));
        await clickQuickly(tester, tester.getCenter(target));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsNothing);
        expectInUse(tester, inUse);
      });
    }
  });

  testWidgets('pressing Enter twice opens the picker once', (tester) async {
    await pumpPage(tester);
    Focus.of(tester.element(find.text('Find'))).requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('the rows reach over the column, their words stand in it', (
    tester,
  ) async {
    await pumpPage(tester);

    final column = tester.getRect(
      find.byKey(const Key('targetProfileSettingsRow')),
    );
    final row = tester.getRect(rowOf('French'));
    expect(row.left, column.left - 12);
    expect(row.right, column.right + 12);

    await tester.tapAt(Offset(row.left + 3, row.center.dy));
    await tester.pumpAndSettle();
    expectInUse(tester, 'French');
  });

  testWidgets('with less motion a new list is there at once', (tester) async {
    await pumpPage(tester, reducesMotion: true);
    await click(tester, inRowOf('Profile first', find.byTooltip('Delete')));
    await tester.tap(inDialog(find.text('Delete')));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(names(tester), isNot(contains('Profile first')));
    expect(find.byType(Dialog), findsNothing);
  });

  group('everything has room', () {
    final hard = [
      ownProfile('1', name: 'Donaudampfschifffahrt' * 8, instruction: 'ä' * 90),
      ownProfile('2', name: 'A name with many words ' * 8),
      ownProfile('3', name: 'x', instruction: 'Write short sentences.\n' * 60),
      for (var i = 4; i <= 30; i++) ownProfile('$i'),
    ];

    for (final locale in AppLocalizations.supportedLocales) {
      for (final (window, menuFontSize) in [
        (const Size(800, 600), 14.0),
        (const Size(800, 600), 20.0),
        (const Size(980, 600), 20.0),
      ]) {
        testWidgets('in $locale at $window with $menuFontSize', (tester) async {
          saveTargetProfiles(hard, chosen: '2');
          final l10n = lookupAppLocalizations(locale);
          await pumpPage(
            tester,
            window: window,
            locale: locale,
            menuFontSize: menuFontSize,
          );
          expect(find.byType(AppSettingsPage), findsOneWidget);

          await tester.ensureVisible(findButton);
          await click(tester, findButton);
          final pen = find.byTooltip(l10n.editPrompt);
          await click(tester, inDialog(pen).hitTestable().first);
          await tester.enterText(name, 'French');
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(find.text(l10n.targetProfileNameTaken), findsOneWidget);
          await click(tester, inDialog(find.text(l10n.cancel)));
          final bin = find.byTooltip(l10n.deleteTargetProfile);
          await click(tester, inDialog(bin).hitTestable().first);
          expect(find.text(l10n.deleteTargetProfileTitle), findsOneWidget);

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
