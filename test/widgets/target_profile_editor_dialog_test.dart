import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_field_note.dart';
import 'package:make_it_sound_natural/widgets/target_profile_editor_dialog.dart';

import '../press_key.dart';
import '../services/saved_target_profiles.dart';
import 'dialog_harness.dart';

/// Saves a new profile only when it is told to.
class _SlowService extends TargetProfileService {
  final Completer<void> go = Completer();
  int calls = 0;

  @override
  Future<TargetProfile> createCustomProfile({
    required String name,
    required String instruction,
  }) async {
    calls++;
    await go.future;
    return super.createCustomProfile(name: name, instruction: instruction);
  }
}

void main() {
  final name = find.byKey(const Key('targetProfileNameField'));
  final instruction = find.byKey(const Key('targetProfileInstructionField'));
  final save = find.widgetWithText(FilledButton, 'Save');

  /// What the editor has returned, one entry for each time it was opened.
  late List<TargetProfile?> results;

  setUp(() {
    results = [];
    saveTargetProfiles([]);
  });

  Future<void> openEditor(
    WidgetTester tester, {
    TargetProfileService? service,
    TargetProfile? profile,
    bool isOpenedWithKeys = false,
    bool isPressedTwice = false,
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    bool reducesMotion = false,
  }) async {
    await pumpDialogPage(
      tester,
      locale: locale,
      menuFontSize: menuFontSize,
      reducesMotion: reducesMotion,
      onOpen: (context) async => results.add(
        await showTargetProfileEditor(
          context: context,
          service: service ?? TargetProfileService(),
          profile: profile,
        ),
      ),
    );
    if (isOpenedWithKeys || isPressedTwice) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      if (isPressedTwice) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      }
    } else {
      await tester.tap(find.text('open'));
    }
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String first, String second) async {
    await tester.enterText(name, first);
    await tester.enterText(instruction, second);
    await tester.pumpAndSettle();
  }

  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save).onPressed != null;

  testWidgets('it saves when both fields have words in them', (tester) async {
    await openEditor(tester);
    expect(find.text('New profile'), findsOneWidget);
    expect(find.text('Required'), findsNWidgets(2));
    expect(canSave(tester), isFalse);

    await fill(tester, 'Letters', ' \n ');
    expect(find.text('Required'), findsOneWidget);
    expect(canSave(tester), isFalse);

    await fill(tester, '  Letters ', ' Formal.\nPolite. ');
    expect(find.text('Required'), findsNothing);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(results.single?.name, 'Letters');
    expect(results.single?.instruction, 'Formal.\nPolite.');
    expect(await TargetProfileService().getCustomProfiles(), results);
  });

  testWidgets('a name that is taken is wrong until it changes', (tester) async {
    await openEditor(tester);
    await fill(tester, ' fREnch ', 'Formal.');

    await tester.tap(save);
    await tester.pumpAndSettle();

    const error = 'A profile with this name already exists.';
    expect(find.text(error), findsOneWidget);
    expect(await TargetProfileService().getCustomProfiles(), isEmpty);
    final field = tester.widget<EditableText>(
      find.descendant(of: name, matching: find.byType(EditableText)),
    );
    expect(field.focusNode.hasFocus, isTrue);

    await tester.enterText(name, 'French letters');
    await tester.pumpAndSettle();
    expect(find.text(error), findsNothing);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(results.single?.name, 'French letters');
  });

  testWidgets('a profile keeps its name when only the rest changes', (
    tester,
  ) async {
    final own = ownProfile('own');
    saveTargetProfiles([own, ownProfile('other')]);
    await openEditor(tester, profile: own);
    expect(find.text('Edit profile'), findsOneWidget);

    await tester.enterText(instruction, 'Cold and long.');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(results.single?.id, 'own');
    expect(results.single?.name, own.name);
    expect(results.single?.instruction, 'Cold and long.');
  });

  testWidgets('Enter in the name saves as soon as that is possible', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.enterText(name, 'Letters');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    await tester.enterText(instruction, 'Formal.');
    await tester.showKeyboard(name);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(results.single?.name, 'Letters');
  });

  testWidgets('two clicks save once, and it closes when that is done', (
    tester,
  ) async {
    final service = _SlowService();
    await openEditor(tester, service: service);
    await fill(tester, 'Letters', 'Formal.');

    await tester.tap(save);
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    service.go.complete();
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(find.byType(Dialog), findsNothing);
    expect(results.single?.name, 'Letters');
  });

  testWidgets(
    'a profile is not lost when the dialog closes before it is saved',
    (
      tester,
    ) async {
      final service = _SlowService();
      await openEditor(tester, service: service);
      await fill(tester, 'Letters', 'Formal.');
      await tester.tap(save);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      service.go.complete();
      await tester.pumpAndSettle();

      expect(results.single?.name, 'Letters');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('without Save nothing changes', (tester) async {
    await openEditor(tester);
    await fill(tester, 'Letters', 'Formal.');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(await TargetProfileService().getCustomProfiles(), isEmpty);
  });

  testWidgets('a click beside it closes it only while nothing is changed', (
    tester,
  ) async {
    const beside = Offset(20, 20);
    final own = ownProfile('own');
    saveTargetProfiles([own]);
    await openEditor(tester, profile: own);
    await tester.enterText(instruction, 'Cold and long.');
    await tester.pumpAndSettle();

    await tester.tapAt(beside);
    await tester.pumpAndSettle();
    expect(find.text('Cold and long.'), findsOneWidget);

    await tester.enterText(instruction, own.instruction);
    await tester.pumpAndSettle();
    await tester.tapAt(beside);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(results, [null]);
  });

  testWidgets('pressing Enter twice opens it once', (tester) async {
    await openEditor(tester, isPressedTwice: true);

    expect(find.byType(Dialog), findsOneWidget);
    expect(results, [null], reason: 'the second one gives up');
  });

  group('the word that says a field is required', () {
    const palette = AppPalette.light;
    final grey = (palette.dim, FontWeight.w400);
    final pink = (palette.pink.ink, FontWeight.w500);
    final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

    Finder wordIn(Finder field, [String word = 'Required']) =>
        find.descendant(of: field, matching: find.text(word));

    (Color?, FontWeight?) lookOf(WidgetTester tester, Finder field) {
      final text = tester.widget<RichText>(
        find.descendant(of: wordIn(field), matching: find.byType(RichText)),
      );
      return (text.text.style?.color, text.text.style?.fontWeight);
    }

    FocusNode focusOf(WidgetTester tester, Finder field) => tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .focusNode;

    double opacityOf(WidgetTester tester, Finder field) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: wordIn(field),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    Future<void> click(WidgetTester tester, Finder target) async {
      await tester.tap(target, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }

    /// Where the parts stand that must not move up or down.
    List<double> linesOf(WidgetTester tester) => [
      for (final part in [name, instruction, save]) ...[
        tester.getRect(part).top,
        tester.getRect(part).bottom,
      ],
    ];

    testWidgets('it is grey in both boxes of a new profile', (tester) async {
      await openEditor(tester);

      expect(lookOf(tester, name), grey);
      expect(lookOf(tester, instruction), grey);
      expect(
        find.descendant(
          of: find.byType(AppFieldNote),
          matching: find.text('Required'),
        ),
        findsNothing,
      );
    });

    testWidgets('it stays for spaces and comes back grey', (tester) async {
      await openEditor(tester);
      final lines = linesOf(tester);

      await tester.enterText(name, '   ');
      await tester.pumpAndSettle();
      expect(wordIn(name), findsOneWidget);

      await tester.enterText(name, 'Letters');
      await tester.pumpAndSettle();
      expect(wordIn(name), findsNothing);
      expect(linesOf(tester), lines);

      await tester.enterText(name, '');
      await tester.pumpAndSettle();
      expect(lookOf(tester, name), grey);
    });

    testWidgets('it comes back when a saved profile is emptied', (
      tester,
    ) async {
      await openEditor(tester, profile: ownProfile('own'));
      expect(find.text('Required'), findsNothing);

      await tester.enterText(instruction, '');
      await tester.pumpAndSettle();

      expect(lookOf(tester, instruction), grey);
      expect(wordIn(name), findsNothing);
    });

    testWidgets(
      'it turns pink when Tab leaves the field empty',
      (tester) async {
        await openEditor(tester);
        final lines = linesOf(tester);

        await pressAndSettle(tester, LogicalKeyboardKey.tab);
        expect(focusOf(tester, instruction).hasFocus, isTrue);
        expect(lookOf(tester, name), pink);
        expect(lookOf(tester, instruction), grey);
        expect(linesOf(tester), lines);

        // Cancel is the next one, Save cannot be used.
        await pressAndSettle(tester, LogicalKeyboardKey.tab);
        expect(lookOf(tester, instruction), pink);

        await click(tester, name);
        expect(lookOf(tester, name), pink);
        await tester.enterText(name, ' ');
        await tester.pumpAndSettle();
        expect(lookOf(tester, name), pink);
      },
      variant: mac,
    );

    testWidgets(
      'a skipped field starts over once it has words',
      (tester) async {
        await openEditor(tester);
        await click(tester, instruction);
        expect(lookOf(tester, name), pink);

        await click(tester, name);
        await tester.enterText(name, 'Letters');
        await tester.pumpAndSettle();
        expect(wordIn(name), findsNothing);

        await tester.enterText(name, '');
        await tester.pumpAndSettle();
        expect(lookOf(tester, name), grey);

        await click(tester, instruction);
        expect(lookOf(tester, name), pink);
      },
      variant: mac,
    );

    testWidgets(
      'a click on an empty spot skips nothing',
      (tester) async {
        await openEditor(tester);

        await click(tester, find.text('New profile'));
        expect(focusOf(tester, name).hasFocus, isFalse);
        expect(lookOf(tester, name), grey);

        // The user goes on to the other field after all.
        await click(tester, instruction);
        expect(lookOf(tester, name), pink);
      },
      variant: mac,
    );

    testWidgets(
      'another app in front skips nothing',
      (tester) async {
        await openEditor(tester);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pumpAndSettle();
        expect(focusOf(tester, name).hasPrimaryFocus, isFalse);
        expect(lookOf(tester, name), grey);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(focusOf(tester, name).hasPrimaryFocus, isTrue);
        expect(lookOf(tester, name), grey);
      },
      variant: mac,
    );

    for (final (way, leave) in [
      (
        'Cancel',
        (WidgetTester tester) => tester.tap(
          find.text('Cancel'),
          kind: PointerDeviceKind.mouse,
        ),
      ),
      (
        'Escape',
        (WidgetTester tester) =>
            tester.sendKeyEvent(LogicalKeyboardKey.escape, platform: 'macos'),
      ),
    ]) {
      for (final (opened, isOpenedWithKeys) in [
        ('by a click', false),
        ('with the keys', true),
      ]) {
        testWidgets(
          '$way skips nothing while a dialog opened $opened goes',
          (tester) async {
            await openEditor(tester, isOpenedWithKeys: isOpenedWithKeys);

            await leave(tester);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 60));

            expect(lookOf(tester, name), grey);
            await tester.pumpAndSettle();
            expect(find.byType(Dialog), findsNothing);
            expect(tester.takeException(), isNull);
          },
          variant: mac,
        );
      }
    }

    testWidgets('a taken name has the error below and no word', (tester) async {
      await openEditor(tester);
      await fill(tester, 'French', 'Formal.');
      final lines = linesOf(tester);

      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: name,
          matching: find.text('A profile with this name already exists.'),
        ),
        findsOneWidget,
      );
      expect(wordIn(name), findsNothing);
      expect(linesOf(tester), lines);
    });

    testWidgets('it fades out and then is gone', (tester) async {
      await openEditor(tester);

      await tester.enterText(name, 'Letters');
      await tester.pump();
      await tester.pump(AppMotion.fade ~/ 2);
      expect(opacityOf(tester, name), inExclusiveRange(0, 1));

      await tester.pumpAndSettle();
      expect(wordIn(name), findsNothing);
    });

    testWidgets('with Reduce Motion it goes and comes at once', (
      tester,
    ) async {
      await openEditor(tester, reducesMotion: true);

      await tester.enterText(name, 'Letters');
      await tester.pump();
      expect(wordIn(name), findsNothing);

      await tester.enterText(name, '');
      await tester.pump();
      expect(opacityOf(tester, name), 1);
    });

    testWidgets(
      'with Reduce Motion it is pink at once',
      (tester) async {
        await openEditor(tester, reducesMotion: true);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
        await tester.pump();

        expect(lookOf(tester, name), pink);
      },
      variant: mac,
    );

    testWidgets('screen readers lose it as soon as it begins to go', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openEditor(tester);

      await tester.enterText(name, 'L');
      await tester.pump();

      expect(wordIn(name), findsOneWidget, reason: 'it is still fading');
      expect(find.semantics.byLabel('Name, Required'), findsNothing);
      semantics.dispose();
    });

    testWidgets('screen readers hear it with the name before the field', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openEditor(tester);

      List<String> labels() => [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];

      expect(labels(), [
        'New profile',
        'Name, Required',
        'Name',
        'Instruction, Required',
        'Instruction',
        'Cancel',
        'Save',
        'Dismiss',
      ]);

      await fill(tester, 'Letters', 'Formal.');
      expect(labels(), [
        'New profile',
        'Name',
        'Instruction',
        'Cancel',
        'Save',
        'Dismiss',
      ]);
      semantics.dispose();
    });

    for (final language in ['de', 'ru', 'ar']) {
      for (final menuFontSize in [12.0, 20.0]) {
        testWidgets(
          'it has room in $language at $menuFontSize points',
          (tester) async {
            final locale = Locale(language);
            final l10n = lookupAppLocalizations(locale);
            await openEditor(
              tester,
              locale: locale,
              menuFontSize: menuFontSize,
            );
            final cancel = find.widgetWithText(OutlinedButton, l10n.cancel);
            List<double> heights() => [
              for (final part in [name, instruction, cancel])
                tester.getRect(part).top,
            ];
            final before = heights();

            final box = tester.getRect(name);
            final word = tester.getRect(wordIn(name, l10n.fieldRequired));
            final label = tester.getRect(
              find.descendant(
                of: name,
                matching: find.text(l10n.targetProfileName),
              ),
            );
            expect(word.top, label.top);
            if (language == 'ar') {
              expect(word.left - box.left, moreOrLessEquals(20));
              expect(label.left - word.right, moreOrLessEquals(12));
            } else {
              expect(box.right - word.right, moreOrLessEquals(20));
              expect(word.left - label.right, moreOrLessEquals(12));
            }

            await tester.enterText(name, 'Letters');
            await tester.pumpAndSettle();
            expect(heights(), before);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
