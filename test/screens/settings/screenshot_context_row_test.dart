import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../../services/held_writes.dart';
import '../../services/url_launcher_stub.dart';
import 'writing_harness.dart';

const _mode = 'screenshot_context_mode';
const _waitingMode = 'pending_screenshot_context_mode';

const String _check = MethodChannelMethods.checkScreenRecordingPermission;
const String _guide = MethodChannelMethods.showPermissionGuide;
const String _closeGuide = MethodChannelMethods.closePermissionGuide;
const String _tellNative = MethodChannelMethods.setScreenshotContextMode;

const _question = 'Send screenshot context?';
const _help = 'Open Screen Recording settings';

/// Keeps the saved settings, but cannot write the mode that is on.
class _UnwritableMode extends InMemorySharedPreferencesStore {
  _UnwritableMode() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.$_mode') throw PlatformException(code: 'full');
    return super.setValue(valueType, key, value);
  }
}

void main() {
  final note = find.byType(AppNote);

  /// What the page shows and what is saved.
  Future<void> expectMode(
    WritingPage page,
    String label, {
    required String saved,
    String? waiting,
    String? waitingLabel,
  }) async {
    expect(page.chosen(screenshotField), [label]);
    expect(await page.saved(_mode) ?? 'off', saved);
    expect(await page.saved(_waitingMode), waiting);
    expect(page.status.isScreenshotWaiting, waiting != null);
    expect(note, waiting == null ? findsNothing : findsOneWidget);
    if (waiting == null) return;
    expect(
      find.textContaining('$waitingLabel will turn on after'),
      findsOneWidget,
    );
  }

  /// The helper has seen that macOS gives the permission now.
  Future<void> grant(WidgetTester tester, WritingPage page) async {
    page.permission = 'granted';
    await page.native.send(MethodChannelMethods.onScreenRecordingGranted);
    await tester.pumpAndSettle();
  }

  group('opens', () {
    testWidgets('with Off, without asking macOS', (tester) async {
      final page = await WritingPage.open(tester);

      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_check), isEmpty);
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('with the mode that is on', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});

      await expectMode(page, 'Around Field', saved: 'fieldArea');
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('with a mode that has lost the permission', (tester) async {
      final page = await WritingPage.open(
        tester,
        saved: {_mode: 'fullScreen'},
        permission: 'manualGrantRequired',
      );

      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fullScreen',
        waitingLabel: 'Full Screen',
      );
      expect(page.native.argumentsOf(_tellNative).last, 'off');
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('with a mode that has got its permission', (tester) async {
      final page = await WritingPage.open(
        tester,
        saved: {_waitingMode: 'activeApplication'},
      );

      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(page.native.argumentsOf(_tellNative).last, 'activeApplication');
    });

    testWidgets('with a mode that still waits', (tester) async {
      final page = await WritingPage.open(
        tester,
        saved: {_waitingMode: 'activeApplication'},
        permission: 'manualGrantRequired',
      );

      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'activeApplication',
        waitingLabel: 'Application',
      );
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('without a mode that this macOS cannot do', (tester) async {
      final page = await WritingPage.open(
        tester,
        saved: {_mode: 'fieldArea', _waitingMode: 'fullScreen'},
        permission: 'unsupported',
      );

      await expectMode(page, 'Off', saved: 'off');
      expect(appToastMessage.value, isNull, reason: 'nobody has asked for it');
    });

    testWidgets('with what is saved until macOS answers', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fullScreen'});
      page.section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();
      final answer = Completer<Object?>();
      page.native.answers[_check] = () => answer.future;

      page.section.value = SettingsSectionId.writing;
      await tester.pumpAndSettle();
      expect(page.chosen(screenshotField), ['Full Screen']);
      expect(note, findsNothing);

      answer.complete({'status': 'manualGrantRequired'});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.hasRunningAnimations, isTrue, reason: 'it unfolds');
      await tester.pumpAndSettle();
      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fullScreen',
        waitingLabel: 'Full Screen',
      );
    });
  });

  group('while macOS is asked as the page opens', () {
    /// Opens the page with [saved], while macOS says [permission]. The look
    /// that the row takes then is answered when the test says so, and every
    /// later one at once.
    Future<(WritingPage, Completer<Object?>)> openUnanswered(
      WidgetTester tester, {
      required Map<String, Object> saved,
      String permission = 'manualGrantRequired',
    }) async {
      final page = await WritingPage.open(
        tester,
        saved: saved,
        permission: permission,
      );
      page.section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();
      final answer = Completer<Object?>();
      var isFirst = true;
      page.native.answers[_check] = () {
        if (!isFirst) return {'status': page.permission};
        isFirst = false;
        return answer.future;
      };
      page.native.calls.clear();
      page.section.value = SettingsSectionId.writing;
      await tester.pumpAndSettle();
      return (page, answer);
    }

    /// The checks and the modes that native has heard of, in their order.
    List<String> screenshotCalls(WritingPage page) => [
      for (final call in page.native.calls)
        if (call.method == _check)
          'check ${call.arguments}'
        else if (call.method == _tellNative)
          'set ${call.arguments}',
    ];

    Future<void> answerGranted(
      WidgetTester tester,
      Completer<Object?> answer,
    ) async {
      answer.complete({'status': 'granted'});
      await tester.pumpAndSettle();
    }

    for (final (name, saved, permission, shown) in [
      (
        'a mode that waits',
        {_waitingMode: 'fullScreen'},
        'manualGrantRequired',
        'Off',
      ),
      ('a mode that is on', {_mode: 'fullScreen'}, 'granted', 'Full Screen'),
    ]) {
      testWidgets('Off wins over $name', (tester) async {
        final (page, answer) = await openUnanswered(
          tester,
          saved: saved,
          permission: permission,
        );
        expect(page.chosen(screenshotField), [shown]);
        final writes = HeldWrites.install(from: (key) => true);

        await page.choose(screenshotField, 'Off');

        expect(page.chosen(screenshotField), ['Off']);
        // At once, and again in the turn of the save, before its first write.
        const told = ['check fullScreen', 'set off', 'set off'];
        expect(writes.isHolding, isTrue);
        expect(screenshotCalls(page), told);
        writes.release();
        await tester.pumpAndSettle();
        await answerGranted(tester, answer);

        await expectMode(page, 'Off', saved: 'off');
        expect(screenshotCalls(page), told, reason: 'the look is outdated');
      });
    }

    testWidgets('another mode takes the place of the one that waits', (
      tester,
    ) async {
      final (page, answer) = await openUnanswered(
        tester,
        saved: {_waitingMode: 'fullScreen'},
      );
      page.permission = 'granted';

      await page.choose(screenshotField, 'Application');
      await page.press('Enable');
      await answerGranted(tester, answer);

      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(screenshotCalls(page), [
        'check fullScreen',
        'check activeApplication',
        'set activeApplication',
      ]);
    });

    testWidgets('another mode takes the place of the one that is on', (
      tester,
    ) async {
      final (page, answer) = await openUnanswered(
        tester,
        saved: {_mode: 'fullScreen'},
        permission: 'granted',
      );

      await page.choose(screenshotField, 'Around Field');
      await answerGranted(tester, answer);

      await expectMode(page, 'Around Field', saved: 'fieldArea');
      expect(screenshotCalls(page), [
        'check fullScreen',
        'check fieldArea',
        'set fieldArea',
      ]);
    });

    testWidgets('the button of the note leads on', (tester) async {
      final (page, answer) = await openUnanswered(
        tester,
        saved: {_waitingMode: 'fullScreen'},
      );

      await page.press(_help);
      answer.complete({'status': 'manualGrantRequired'});
      await tester.pumpAndSettle();

      expect(page.native.argumentsOf(_guide), hasLength(1));
      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fullScreen',
        waitingLabel: 'Full Screen',
      );
    });
  });

  group('when the page is opened again while a mode is being turned on', () {
    Future<void> reopen(WritingPage page, WidgetTester tester) async {
      for (final section in [
        SettingsSectionId.about,
        SettingsSectionId.writing,
      ]) {
        page.section.value = section;
        await tester.pumpAndSettle();
      }
    }

    for (final (name, saved) in [
      ('from Off', 'off'),
      ('from another mode', 'fieldArea'),
    ]) {
      testWidgets('Off wins $name', (tester) async {
        final page = await WritingPage.open(tester, saved: {_mode: saved});
        final writes = HeldWrites.install(
          from: (key) => key.endsWith(_waitingMode),
        );
        page.native.calls.clear();
        await page.choose(screenshotField, 'Full Screen');
        if (saved == 'off') await page.press('Enable');
        expect(writes.isHolding, isTrue);
        expect(page.native.argumentsOf(_check), isEmpty);
        await reopen(page, tester);

        await page.choose(screenshotField, 'Off');
        expect(page.native.argumentsOf(_tellNative), ['off']);
        writes.release();
        await tester.pumpAndSettle();

        await expectMode(page, 'Off', saved: 'off');
        expect(page.native.argumentsOf(_tellNative), everyElement('off'));
        expect(page.native.argumentsOf(_guide), isEmpty);
      });
    }

    for (final status in ['granted', 'manualGrantRequired', 'unsupported']) {
      testWidgets('Off wins over a look that answers $status later', (
        tester,
      ) async {
        addTearDown(dismissAppToast);
        final page = await WritingPage.open(
          tester,
          saved: {_mode: 'fieldArea'},
        );
        final answer = Completer<Object?>();
        page.native.answers[_check] = () => answer.future;
        await page.choose(screenshotField, 'Full Screen');
        page.native.answers[_check] = () => {'status': 'granted'};
        await reopen(page, tester);
        await page.choose(screenshotField, 'Off');
        final told = page.native.argumentsOf(_tellNative).length;

        answer.complete({'status': status});
        await tester.pumpAndSettle();

        await expectMode(page, 'Off', saved: 'off');
        expect(page.native.argumentsOf(_tellNative), hasLength(told));
        expect(page.native.argumentsOf(_guide), isEmpty);
        expect(appToastMessage.value, isNull);
      });
    }

    testWidgets('Off wins over a save that waits for its turn', (tester) async {
      final page = await WritingPage.open(tester);
      final answer = Completer<Object?>();
      page.native.answers[_check] = () => answer.future;
      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');
      await reopen(page, tester);
      // The helper's look takes its turn and holds it, so the save and Off
      // queue up behind it.
      final writes = HeldWrites.install(from: (key) => key == 'flutter.$_mode');
      page.native.answers[_check] = () => {'status': 'manualGrantRequired'};
      final seen = page.native.send(
        MethodChannelMethods.onScreenRecordingGranted,
      );
      await tester.pumpAndSettle();
      expect(writes.isHolding, isTrue);
      answer.complete({'status': 'granted'});
      await tester.pumpAndSettle();
      final told = page.native.argumentsOf(_tellNative).length;

      await page.choose(screenshotField, 'Off');
      writes.release();
      await seen;
      await tester.pumpAndSettle();

      await expectMode(page, 'Off', saved: 'off');
      expect(
        page.native.argumentsOf(_tellNative).skip(told),
        everyElement('off'),
      );
    });
  });

  group('Off clicked while a step of turning a mode on is held', () {
    const offCalls = 'set off';

    /// The modes that native has heard of, in their order.
    List<String> told(WritingPage page) => [
      for (final mode in page.native.argumentsOf(_tellNative)) 'set $mode',
    ];

    String labelOf(String mode) => switch (mode) {
      'fieldArea' => 'Around Field',
      'fullScreen' => 'Full Screen',
      _ => 'Off',
    };

    /// Each step holds what it is named after, and hands back what lets it go.
    final steps = <String, VoidCallback Function(WritingPage)>{
      'saving the waiting mode': (page) => HeldWrites.install(
        from: (key) => key.endsWith(_waitingMode),
      ).release,
      'the permission check': (page) {
        final answer = Completer<Object?>();
        page.native.answers[_check] = () {
          page.native.answers[_check] = () => {'status': 'granted'};
          return answer.future;
        };
        return () => answer.complete({'status': 'granted'});
      },
      'the native call': (page) {
        final answer = Completer<Object?>();
        page.native.answers[_tellNative] = () {
          page.native.answers.remove(_tellNative);
          return answer.future;
        };
        return () => answer.complete(null);
      },
      'saving the active mode': (page) =>
          HeldWrites.install(from: (key) => key == 'flutter.$_mode').release,
      'clearing the waiting mode': (page) {
        var writes = 0;
        return HeldWrites.install(
          from: (key) => key.endsWith(_waitingMode) && ++writes == 2,
        ).release;
      },
    };

    for (final MapEntry(key: step, value: hold) in steps.entries) {
      for (final from in ['off', 'fieldArea']) {
        for (final isReopened in [false, true]) {
          final page = isReopened ? ', with the page reopened' : '';
          testWidgets('at $step, from $from$page', (tester) async {
            final page = await WritingPage.open(tester, saved: {_mode: from});
            final release = hold(page);
            await page.choose(screenshotField, 'Full Screen');
            if (from == 'off') await page.press('Enable');
            if (isReopened) {
              page.section.value = SettingsSectionId.about;
              await tester.pumpAndSettle();
              page.section.value = SettingsSectionId.writing;
              await tester.pumpAndSettle();
            }
            // Never Off while native has a mode.
            final held = page.native.argumentsOf(_tellNative).last! as String;
            expect(page.chosen(screenshotField), [labelOf(held)]);
            final before = told(page).length;

            await page.choose(screenshotField, 'Off');

            expect(page.chosen(screenshotField), ['Off']);
            expect(told(page).skip(before).first, offCalls, reason: 'at once');

            release();
            await tester.pumpAndSettle();

            await expectMode(page, 'Off', saved: 'off');
            expect(told(page).skip(before), everyElement(offCalls));
            expect(page.native.argumentsOf(_guide), isEmpty);
            expect(appToastMessage.value, isNull);
          });
        }
      }
    }

    for (final from in ['off', 'fieldArea']) {
      testWidgets('another mode counts right after it, from $from', (
        tester,
      ) async {
        final page = await WritingPage.open(tester, saved: {_mode: from});
        final answer = Completer<Object?>();
        page.native.answers[_check] = () => answer.future;
        await page.choose(screenshotField, 'Full Screen');
        if (from == 'off') await page.press('Enable');
        await page.choose(screenshotField, 'Off');
        page.native.answers[_check] = () => {'status': 'granted'};

        await page.choose(screenshotField, 'Application');
        await page.press('Enable');
        answer.complete({'status': 'granted'});
        await tester.pumpAndSettle();

        await expectMode(page, 'Application', saved: 'activeApplication');
        expect(told(page).last, 'set activeApplication');
      });
    }

    testWidgets('before System Settings opens, it does not open', (
      tester,
    ) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      final writes = HeldWrites.install(
        from: (key) => key.endsWith(PermissionTrip.key),
      );
      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');
      expect(writes.isHolding, isTrue);

      await page.choose(screenshotField, 'Off');
      writes.release();
      await tester.pumpAndSettle();

      await expectMode(page, 'Off', saved: 'off');
      expect(page.launched, isEmpty);
      expect(await page.saved(PermissionTrip.key), isNull);
      expect(page.native.calls.last.method, isNot(_guide));
      expect(page.native.argumentsOf(_closeGuide), hasLength(1));
      expect(appToastMessage.value, isNull);
    });
  });

  testWidgets('shows the mode that native has when saving it fails', (
    tester,
  ) async {
    addTearDown(dismissAppToast);
    final page = await WritingPage.open(tester);
    final usual = SharedPreferencesStorePlatform.instance;
    addTearDown(() => SharedPreferencesStorePlatform.instance = usual);
    SharedPreferencesStorePlatform.instance = _UnwritableMode();

    await page.choose(screenshotField, 'Full Screen');
    await page.press('Enable');

    expect(page.native.argumentsOf(_tellNative).last, 'fullScreen');
    expect(page.chosen(screenshotField), ['Full Screen']);
    expect(note, findsNothing);
    expect(
      appToastMessage.value,
      'Could not save screenshot context. Try again.',
    );
  });

  group('from Off to a mode', () {
    testWidgets('asks first, and every way to say no changes nothing', (
      tester,
    ) async {
      final page = await WritingPage.open(tester);

      for (final cancel in [
        () => page.press('Cancel'),
        () => page.type(LogicalKeyboardKey.escape),
        () async {
          await tester.tapAt(const Offset(4, 700));
          await tester.pumpAndSettle();
        },
      ]) {
        await page.choose(screenshotField, 'Full Screen');
        expect(find.text(_question), findsOneWidget);
        await cancel();
        expect(find.text(_question), findsNothing);
      }

      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_check), isEmpty);
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('turns it on when macOS has given the permission', (
      tester,
    ) async {
      final page = await WritingPage.open(tester);
      final settings = await SharedPreferences.getInstance();
      String? waiting;
      page.native.answers[_check] = () {
        waiting = settings.getString(_waitingMode);
        return {'status': 'granted'};
      };

      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');

      expect(waiting, 'fullScreen', reason: 'macOS may restart the app');
      await expectMode(page, 'Full Screen', saved: 'fullScreen');
      expect(page.native.argumentsOf(_check), ['fullScreen']);
      expect(page.native.argumentsOf(_tellNative).last, 'fullScreen');
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('waits beside the guide, and is on once that has seen the '
        'permission', (tester) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );

      await page.choose(screenshotField, 'Application');
      await page.press('Enable');

      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        page.native.argumentsOf(_guide).single,
        {
          'permission': 'screenRecording',
          'title': l10n.permissionGuideScreenRecordingTitle,
          'drag': l10n.permissionGuideDragTop,
          'turnOn': l10n.permissionGuideTurnOn,
          'link': l10n.permissionGuideAlreadyOn,
          'oldEntryTitle': l10n.permissionGuideOldEntryTitle,
          'oldEntry': l10n.permissionGuideOldEntry,
          'granted': l10n.screenRecordingGranted,
        },
      );
      expect(page.launched, [screenRecordingList]);
      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'activeApplication',
        waitingLabel: 'Application',
      );

      await grant(tester, page);

      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(page.native.argumentsOf(_tellNative).last, 'activeApplication');
    });

    testWidgets('is on when the permission has come before the guide', (
      tester,
    ) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      page.native.answers[_guide] = () {
        page.permission = 'granted';
        return true;
      };

      await page.choose(screenshotField, 'Application');
      await page.press('Enable');

      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(page.launched, isEmpty);
    });

    testWidgets('says so when System Settings does not open', (tester) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      page.opensSettings = false;

      await page.choose(screenshotField, 'Application');
      await page.press('Enable');

      expect(
        appToastMessage.value,
        'Please open System Settings > Privacy & Security > '
        'Screen & System Audio Recording',
      );

      await grant(tester, page);
      expect(appToastMessage.value, isNull);
    });

    testWidgets('opens no guide for whoever has left the page', (tester) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      final answer = Completer<Object?>();
      page.native.answers[_check] = () => answer.future;
      await page.choose(screenshotField, 'Application');
      await page.press('Enable');

      page.section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();
      answer.complete({'status': 'manualGrantRequired'});
      await tester.pumpAndSettle();

      expect(page.native.argumentsOf(_guide), isEmpty);
      expect(page.launched, isEmpty);
      expect(await page.saved(_waitingMode), 'activeApplication');
    });

    testWidgets('says so when this macOS cannot do it', (tester) async {
      addTearDown(dismissAppToast);
      final page = await WritingPage.open(tester, permission: 'unsupported');

      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');

      expect(
        appToastMessage.value,
        'Screenshot context requires macOS 14 or later.',
      );
      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_guide), isEmpty);
    });
  });

  group('from one mode to another', () {
    testWidgets('does not ask again', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});

      await page.choose(screenshotField, 'Application');

      expect(find.text(_question), findsNothing);
      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(page.native.argumentsOf(_check), [
        'fieldArea',
        'activeApplication',
      ]);
    });

    testWidgets('waits when the permission is gone', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});
      page.permission = 'manualGrantRequired';

      await page.choose(screenshotField, 'Application');

      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'activeApplication',
        waitingLabel: 'Application',
      );
      expect(page.native.argumentsOf(_tellNative).last, 'off');
    });

    testWidgets('goes back to Off without a question', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});

      await page.choose(screenshotField, 'Off');

      expect(find.text(_question), findsNothing);
      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_tellNative).last, 'off');
      expect(page.native.argumentsOf(_guide), isEmpty);
      expect(page.native.argumentsOf(_closeGuide), [
        {'permission': 'screenRecording'},
      ]);
    });
  });

  group('while a mode waits', () {
    Future<WritingPage> pumpWaiting(
      WidgetTester tester, {
      bool reducesMotion = false,
    }) => WritingPage.open(
      tester,
      saved: {_waitingMode: 'fullScreen'},
      permission: 'manualGrantRequired',
      reducesMotion: reducesMotion,
    );

    testWidgets('the note leads on without another question', (tester) async {
      final page = await pumpWaiting(tester);

      await page.press(_help);
      expect(find.text(_question), findsNothing);
      expect(page.native.argumentsOf(_guide), hasLength(1));
      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fullScreen',
        waitingLabel: 'Full Screen',
      );

      page.permission = 'granted';
      await page.press(_help);
      await expectMode(page, 'Full Screen', saved: 'fullScreen');
      expect(page.native.argumentsOf(_guide), hasLength(1));
    });

    testWidgets('Off wins over a permission that comes later', (tester) async {
      final page = await pumpWaiting(tester);
      final answer = Completer<Object?>();
      page.native.answers[_check] = () => answer.future;
      // The helper has seen the permission, and macOS has not answered yet.
      final seen = page.native.send(
        MethodChannelMethods.onScreenRecordingGranted,
      );
      await tester.pump();

      await page.choose(screenshotField, 'Off');
      answer.complete({'status': 'granted'});
      await seen;
      await tester.pumpAndSettle();

      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_tellNative).last, 'off');
      expect(page.native.argumentsOf(_closeGuide), hasLength(1));
    });

    testWidgets('Off wins while a grant is being saved', (tester) async {
      final page = await pumpWaiting(tester);
      final writes = HeldWrites.install(
        from: (key) => key.endsWith(_waitingMode),
      );
      page.permission = 'granted';
      final seen = page.native.send(
        MethodChannelMethods.onScreenRecordingGranted,
      );
      await tester.pump();
      expect(writes.isHolding, isTrue);
      final told = page.native.argumentsOf(_tellNative).length;

      await page.choose(screenshotField, 'Off');
      expect(
        page.native.argumentsOf(_tellNative).skip(told),
        ['off'],
        reason: 'native hears of Off at once',
      );
      writes.release();
      await seen;
      await tester.pumpAndSettle();

      await expectMode(page, 'Off', saved: 'off');
      expect(
        page.native.argumentsOf(_tellNative).skip(told),
        everyElement('off'),
      );
    });

    testWidgets('Off wins over a grant that comes while Off is being saved', (
      tester,
    ) async {
      final page = await pumpWaiting(tester);
      final writes = HeldWrites.install(
        from: (key) => key == 'flutter.$_mode',
      );
      final told = page.native.argumentsOf(_tellNative).length;
      await page.choose(screenshotField, 'Off');
      expect(writes.isHolding, isTrue);

      page.permission = 'granted';
      final seen = page.native.send(
        MethodChannelMethods.onScreenRecordingGranted,
      );
      await tester.pump();
      writes.release();
      await seen;
      await tester.pumpAndSettle();

      await expectMode(page, 'Off', saved: 'off');
      expect(
        page.native.argumentsOf(_tellNative).skip(told),
        everyElement('off'),
      );
    });

    testWidgets('a click on Off takes it back', (tester) async {
      final page = await pumpWaiting(tester);

      await page.choose(screenshotField, 'Off');

      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_tellNative).last, 'off');
    });

    testWidgets('another mode can take its place', (tester) async {
      final page = await pumpWaiting(tester);

      await page.choose(screenshotField, 'Around Field');
      await page.press('Enable');

      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fieldArea',
        waitingLabel: 'Around Field',
      );
    });

    testWidgets('the focus stays on the page when the note goes', (
      tester,
    ) async {
      final page = await pumpWaiting(tester);
      page.permission = 'granted';

      await page.tabTo(find.text(_help));
      await page.type(LogicalKeyboardKey.enter);

      expect(note, findsNothing);
      final focus = FocusManager.instance.primaryFocus;
      expect(focus, isNotNull);
      expect(focus, isNot(isA<FocusScopeNode>()));
    });

    testWidgets('the note goes at once with less motion', (tester) async {
      final page = await pumpWaiting(tester, reducesMotion: true);
      final field = find.byKey(contextField);
      final before = tester.getTopLeft(field).dy;

      await tester.tap(page.choice(screenshotField, 'Off'));
      await tester.pump();
      await tester.pump();

      expect(tester.getTopLeft(field).dy, lessThan(before - 50));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(field).dy, lessThan(before - 50));
    });
  });

  testWidgets('a double click asks and answers once', (tester) async {
    final page = await WritingPage.open(
      tester,
      permission: 'manualGrantRequired',
    );
    final answer = Completer<Object?>();
    page.native.answers[_check] = () => answer.future;
    final mode = tester.getCenter(page.choice(screenshotField, 'Application'));
    await tester.tapAt(mode);
    await tester.tapAt(mode);
    await tester.pumpAndSettle();
    expect(find.text(_question), findsOneWidget);
    await page.press('Enable');

    // macOS has not answered yet.
    await page.choose(screenshotField, 'Around Field');

    expect(page.native.argumentsOf(_check), hasLength(1));
    answer.complete({'status': 'manualGrantRequired'});
    await tester.pumpAndSettle();
    expect(page.native.argumentsOf(_guide), hasLength(1));
  });

  testWidgets('the open guide does not keep the row busy', (tester) async {
    final page = await WritingPage.open(
      tester,
      permission: 'manualGrantRequired',
    );
    await page.choose(screenshotField, 'Application');
    await page.press('Enable');

    await page.choose(screenshotField, 'Off');

    await expectMode(page, 'Off', saved: 'off');
    expect(page.native.argumentsOf(_closeGuide), [
      {'permission': 'screenRecording'},
    ]);
  });

  testWidgets('the keyboard does everything and keeps its place', (
    tester,
  ) async {
    final page = await WritingPage.open(tester);
    final mode = page.choice(screenshotField, 'Around Field');
    await page.tabTo(page.choice(screenshotField, 'Off'));

    await page.type(LogicalKeyboardKey.arrowRight);
    expect(find.text(_question), findsOneWidget);
    await page.type(LogicalKeyboardKey.escape);
    expect(page.chosen(screenshotField), ['Off']);
    expect(page.hasFocus(mode), isTrue);

    await page.type(LogicalKeyboardKey.space);
    await page.type(LogicalKeyboardKey.enter);
    expect(page.chosen(screenshotField), ['Around Field']);
    expect(page.hasFocus(mode), isTrue);

    await page.type(LogicalKeyboardKey.arrowRight);
    expect(page.chosen(screenshotField), ['Application']);
  });

  group('when the page is gone before the answer', () {
    testWidgets('the mode is saved, and the list knows it', (tester) async {
      final page = await WritingPage.open(tester);
      final answer = Completer<Object?>();
      page.native.answers[_check] = () => answer.future;
      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');
      page.section.value = SettingsSectionId.shortcuts;
      await tester.pumpAndSettle();

      answer.complete({'status': 'granted'});
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(await page.saved(_mode), 'fullScreen');
      expect(await page.saved(_waitingMode), isNull);
      expect(page.native.argumentsOf(_tellNative).last, 'fullScreen');
      expect(page.status.isScreenshotWaiting, isFalse);
    });

    testWidgets('a waiting mode turns on from the helper', (tester) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');
      page.section.value = SettingsSectionId.shortcuts;
      await tester.pumpAndSettle();
      expect(page.status.isScreenshotWaiting, isTrue);

      await grant(tester, page);

      expect(tester.takeException(), isNull);
      expect(await page.saved(_mode), 'fullScreen');
      expect(await page.saved(_waitingMode), isNull);
      expect(page.status.isScreenshotWaiting, isFalse);
    });

    testWidgets('no message comes', (tester) async {
      final page = await WritingPage.open(tester);
      final answer = Completer<Object?>();
      page.native.answers[_check] = () => answer.future;
      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');
      page.section.value = SettingsSectionId.shortcuts;
      await tester.pumpAndSettle();

      answer.complete({'status': 'unsupported'});
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(appToastMessage.value, isNull);
      expect(await page.saved(_waitingMode), isNull);
    });
  });

  testWidgets('works on when the native side fails', (tester) async {
    final page = await WritingPage.open(tester);
    Never fail() => throw PlatformException(code: 'failed');
    for (final method in [_check, _guide, _tellNative]) {
      page.native.answers[method] = fail;
    }

    await page.choose(screenshotField, 'Full Screen');
    await page.press('Enable');
    await expectMode(
      page,
      'Off',
      saved: 'off',
      waiting: 'fullScreen',
      waitingLabel: 'Full Screen',
    );

    page.native.answers
      ..remove(_tellNative)
      ..[_check] = () => {'status': 'granted'};
    await page.press(_help);
    await expectMode(page, 'Full Screen', saved: 'fullScreen');
  });

  group('goes back with a red message when native does not take', () {
    /// Native fails while [label] is chosen.
    Future<void> chooseInVain(WritingPage page, String label) async {
      addTearDown(dismissAppToast);
      page.native.answers[_tellNative] = () =>
          throw PlatformException(code: 'failed');
      await page.choose(screenshotField, label);
    }

    void expectMessage(WidgetTester tester) {
      final toast = tester.widget<AppToast>(find.byType(AppToast));
      expect(toast.message, 'Could not save screenshot context. Try again.');
      expect(toast.kind, AppToastKind.error);
    }

    testWidgets('another mode', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});

      await chooseInVain(page, 'Application');

      await expectMode(page, 'Around Field', saved: 'fieldArea');
      expectMessage(tester);

      page.native.answers.remove(_tellNative);
      await page.choose(screenshotField, 'Application');
      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(find.byType(AppToast), findsNothing);
    });

    testWidgets('Off', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});

      await chooseInVain(page, 'Off');

      await expectMode(page, 'Around Field', saved: 'fieldArea');
      expectMessage(tester);
    });

    testWidgets('Off while a mode waits', (tester) async {
      final page = await WritingPage.open(
        tester,
        saved: {_waitingMode: 'fullScreen'},
        permission: 'manualGrantRequired',
      );

      await chooseInVain(page, 'Off');

      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fullScreen',
        waitingLabel: 'Full Screen',
      );
      expectMessage(tester);
    });
  });

  testWidgets('a failure that nobody expects leaves it working', (
    tester,
  ) async {
    final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});
    page.native.answers[_tellNative] = () => throw MissingPluginException();
    final failures = <Object>[];
    await runZonedGuarded(
      () => page.choose(screenshotField, 'Application'),
      (error, _) => failures.add(error),
    );
    expect(failures.single, isA<MissingPluginException>());

    page.native.answers.remove(_tellNative);
    await page.choose(screenshotField, 'Full Screen');

    await expectMode(page, 'Full Screen', saved: 'fullScreen');
  });
}
