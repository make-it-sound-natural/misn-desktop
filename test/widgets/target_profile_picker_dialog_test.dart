import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';
import 'package:make_it_sound_natural/widgets/target_profile_picker_dialog.dart';
import 'package:make_it_sound_natural/widgets/target_profile_row.dart';

import '../services/saved_target_profiles.dart';
import 'dialog_harness.dart';

/// Answers a search only when it is told to.
class _SlowService extends TargetProfileService {
  final Map<String, Completer<void>> _gates = {};

  Completer<void> _gateOf(String query) => _gates[query] ??= Completer();

  void answer(String query) => _gateOf(query).complete();

  @override
  Future<List<TargetProfile>> searchProfiles(
    String query, {
    String? Function(TargetProfile profile)? localNameOf,
  }) async {
    await _gateOf(query).future;
    return super.searchProfiles(query, localNameOf: localNameOf);
  }
}

void main() {
  final search = find.byKey(const Key('targetProfileSearchField'));
  final add = find.byKey(const Key('addTargetProfileButton'));
  final many = [for (var i = 1; i <= 30; i++) ownProfile('p$i')];

  /// What the picker has returned, one entry for each time it was opened.
  late List<TargetProfile?> results;
  late int changes;

  setUp(() {
    results = [];
    changes = 0;
    saveTargetProfiles([]);
  });

  Future<void> showPicker(
    WidgetTester tester, {
    TargetProfile? current,
    TargetProfileService? service,
    bool isForced = false,
    Locale locale = const Locale('en'),
    bool reducesMotion = false,
  }) async {
    addTearDown(dismissAppToast);
    await pumpDialogPage(
      tester,
      locale: locale,
      reducesMotion: reducesMotion,
      onOpen: (context) async => results.add(
        await showAppDialog<TargetProfile>(
          context: context,
          barrierDismissible: !isForced,
          builder: (_) => TargetProfilePickerDialog(
            service: service ?? TargetProfileService(),
            currentProfile: current,
            forceSelection: isForced,
            onChanged: () => changes++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
  }

  Future<void> openPicker(
    WidgetTester tester, {
    TargetProfile? current,
    bool isForced = false,
    Locale locale = const Locale('en'),
  }) async {
    await showPicker(
      tester,
      current: current,
      isForced: isForced,
      locale: locale,
    );
    await tester.pumpAndSettle();
  }

  Finder rowOf(String name) => find.ancestor(
    of: find.text(name),
    matching: find.byType(TargetProfileRow),
  );
  Finder inRowOf(String name, Finder what) =>
      find.descendant(of: rowOf(name), matching: what);

  /// The names in the list, from top to bottom.
  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<TargetProfileRow>(
      find.byType(TargetProfileRow),
    ))
      row.profile.name,
  ];

  testWidgets('a click returns the profile', (tester) async {
    await openPicker(tester);
    await tester.tap(find.text('French'));
    await tester.pumpAndSettle();

    expect(results.single?.id, 'french');
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('pressing Enter twice on a row closes only the picker', (
    tester,
  ) async {
    await openPicker(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.pumpAndSettle();

    expect(results.single?.id, 'americanEnglish');
    expect(find.text('open'), findsOneWidget);
  });

  group('the search', () {
    testWidgets('knows what the language of the app calls a language', (
      tester,
    ) async {
      await openPicker(tester, locale: const Locale('ru'));

      await tester.enterText(search, 'НЕМЕЦ');
      await tester.pumpAndSettle();
      expect(names(tester), ['German']);

      await tester.enterText(search, 'english');
      await tester.pumpAndSettle();
      expect(names(tester), ['American English', 'British English']);
    });

    testWidgets('takes the only one with Enter, faster than the list', (
      tester,
    ) async {
      await openPicker(tester);

      await tester.enterText(search, 'fren');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(results.single?.id, 'french');
    });

    testWidgets('does not guess when Enter finds several or none', (
      tester,
    ) async {
      await openPicker(tester);

      for (final query in ['english', 'klingon', '']) {
        await tester.enterText(search, query);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }

      expect(results, isEmpty);
      final field = tester.widget<EditableText>(
        find.descendant(of: search, matching: find.byType(EditableText)),
      );
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('starts at the top and keeps the height of the list', (
      tester,
    ) async {
      saveTargetProfiles(many);
      await openPicker(tester, current: many[19]);
      final scroll = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(SingleChildScrollView),
      );
      final list = tester.getRect(scroll);

      await tester.enterText(search, 'profile');
      await tester.pumpAndSettle();
      expect(names(tester), hasLength(30));
      expect(
        tester.getRect(rowOf('Profile p1')).top,
        moreOrLessEquals(list.top + 6),
      );

      await tester.enterText(search, 'klingon');
      await tester.pumpAndSettle();
      expect(find.text('No matching target profiles'), findsOneWidget);
      expect(tester.getRect(scroll), list);
    });

    testWidgets('forgets an answer that comes after a newer one', (
      tester,
    ) async {
      final service = _SlowService()..answer('');
      await showPicker(tester, service: service);
      await tester.pumpAndSettle();

      await tester.enterText(search, 'english');
      await tester.enterText(search, 'british');
      service.answer('british');
      await tester.pumpAndSettle();
      service.answer('english');
      await tester.pumpAndSettle();

      expect(names(tester), ['British English']);
    });

    for (final (moment, wait) in [
      ('while the picker goes', const Duration(milliseconds: 30)),
      ('after the picker is gone', const Duration(seconds: 1)),
    ]) {
      testWidgets('may answer $moment', (tester) async {
        final service = _SlowService()..answer('');
        await showPicker(tester, service: service);
        await tester.pumpAndSettle();
        await tester.enterText(search, 'fren');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(wait);

        service.answer('fren');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(results, [null]);
        expect(find.text('open'), findsOneWidget);
      });
    }

    testWidgets('has a name also when there is a text in it', (tester) async {
      final semantics = tester.ensureSemantics();
      await openPicker(tester);
      final field = find.descendant(
        of: search,
        matching: find.byType(EditableText),
      );
      await tester.enterText(search, 'klingon');
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(field),
        containsSemantics(
          label: lookupAppLocalizations(
            const Locale('en'),
          ).searchTargetProfiles,
          value: 'klingon',
          isTextField: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('No matching target profiles')),
        containsSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });
  });

  testWidgets('the words of the search stand above the names', (tester) async {
    await openPicker(tester);

    final names = find.descendant(
      of: find.byType(TargetProfileRow),
      matching: find.byType(NameText),
    );
    expect(
      tester.getTopLeft(find.text('Search languages and dialects…')).dx,
      tester.getTopLeft(names.first).dx,
    );
  });

  testWidgets('the list shows that there is more of it', (tester) async {
    saveTargetProfiles(many);
    await openPicker(tester);

    expect(
      find.ancestor(
        of: find.byType(TargetProfileRow).first,
        matching: find.byType(AppScrollEdges),
      ),
      findsOneWidget,
    );
  });

  testWidgets('it opens with the profile in use in the middle', (tester) async {
    saveTargetProfiles(many);
    await showPicker(tester, current: many[19], reducesMotion: true);

    final list = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    bool isPainted() => tester
        .widget<Visibility>(
          find.descendant(of: list, matching: find.byType(Visibility)),
        )
        .visible;
    await tester.pump();
    await tester.pump();
    expect(rowOf('Profile p20'), findsOneWidget);
    expect(isPainted(), isFalse, reason: 'it stood at its top');

    await tester.pump();
    expect(isPainted(), isTrue);
    expect(
      tester.getCenter(rowOf('Profile p20')).dy,
      moreOrLessEquals(tester.getCenter(list).dy, epsilon: 1),
    );
  });

  testWidgets('Tab goes through the whole list before it goes on', (
    tester,
  ) async {
    saveTargetProfiles([]);
    await openPicker(tester, isForced: true);
    final box = tester.getRect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(SingleChildScrollView),
      ),
    );

    final order = <String>[];
    for (var i = 0; i < TargetProfileService.builtInProfiles.length + 1; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus!;
      final row = focus.context!
          .findAncestorWidgetOfExactType<TargetProfileRow>();
      order.add(row?.profile.id ?? 'add');
      if (row == null) continue;
      expect(focus.rect.top, greaterThanOrEqualTo(box.top));
      expect(focus.rect.bottom, lessThanOrEqualTo(box.bottom));
    }

    expect(order, [
      for (final row in tester.widgetList<TargetProfileRow>(
        find.byType(TargetProfileRow),
      ))
        row.profile.id,
      'add',
    ]);
  });

  testWidgets('the first question of the app wants an answer', (tester) async {
    await openPicker(
      tester,
      current: TargetProfileService.builtInProfiles.first,
      isForced: true,
    );
    expect(find.text('Cancel'), findsNothing);
    expect(
      tester
          .widgetList<TargetProfileRow>(find.byType(TargetProfileRow))
          .where((row) => row.isChosen),
      isEmpty,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    await tester.enterText(search, 'japan');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(results.single?.id, 'japanese');
  });

  group('own profiles', () {
    final first = ownProfile('first');
    final second = ownProfile('second');
    final name = find.byKey(const Key('targetProfileNameField'));

    setUp(() => saveTargetProfiles([first, second], chosen: 'first'));

    testWidgets('a new one is taken at once', (tester) async {
      await openPicker(tester, current: first);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget, reason: 'only the editor');

      await tester.enterText(name, 'Letters');
      await tester.enterText(
        find.byKey(const Key('targetProfileInstructionField')),
        'Formal.',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(results.single?.name, 'Letters');
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('without a new one the list comes back as it was', (
      tester,
    ) async {
      await openPicker(tester, current: first);
      await tester.enterText(search, 'french');
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(names(tester), ['French']);
      expect(changes, 0);
      expect(results, isEmpty);
    });

    testWidgets('one that is not in use changes in the list', (tester) async {
      await openPicker(tester, current: first);
      await tester.tap(inRowOf('Profile second', find.byTooltip('Edit')));
      await tester.pumpAndSettle();
      await tester.enterText(name, 'Letters');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(names(tester), containsAll(['Profile first', 'Letters']));
      expect(names(tester), isNot(contains('Profile second')));
      expect(changes, 1);
      expect(appToastMessage.value, isNull);
      expect(results, isEmpty);
    });

    testWidgets('the one in use is taken again when it has changed', (
      tester,
    ) async {
      await openPicker(tester, current: first);
      await tester.tap(inRowOf('Profile first', find.byTooltip('Edit')));
      await tester.pumpAndSettle();
      await tester.enterText(name, 'Letters');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(results.single?.name, 'Letters');
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('one that is not in use leaves the list', (tester) async {
      await openPicker(tester, current: first);
      await tester.tap(inRowOf('Profile second', find.byTooltip('Delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(names(tester), isNot(contains('Profile second')));
      expect(appToastMessage.value, 'Profile deleted');
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
      expect(changes, 1);
      expect(results, isEmpty);
    });

    testWidgets('the default takes the place of the one in use', (
      tester,
    ) async {
      await openPicker(tester, current: first);
      await tester.tap(inRowOf('Profile first', find.byTooltip('Delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(results.single?.id, 'americanEnglish');
      expect(find.byType(Dialog), findsNothing);
      expect(appToastMessage.value, isNull, reason: 'the page says it');
    });
  });
}
