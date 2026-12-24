import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'writing_harness.dart';

const _mode = 'screenshot_context_mode';
const _waitingMode = 'pending_screenshot_context_mode';

const String _check = MethodChannelMethods.checkScreenRecordingPermission;
const String _request = MethodChannelMethods.requestScreenRecordingPermission;
const String _guide =
    MethodChannelMethods.presentScreenRecordingPermissionGuide;
const String _tellNative = MethodChannelMethods.setScreenshotContextMode;

const _question = 'Send screenshot context?';
const _help = 'Open Screen Recording settings';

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

  group('opens', () {
    testWidgets('with Off, without asking macOS', (tester) async {
      final page = await WritingPage.open(tester);

      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_check), isEmpty);
      expect(page.native.argumentsOf(_request), isEmpty);
    });

    testWidgets('with the mode that is on', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});

      await expectMode(page, 'Around Field', saved: 'fieldArea');
      expect(page.native.argumentsOf(_request), isEmpty);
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
      expect(page.native.argumentsOf(_request), isEmpty);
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
      expect(page.native.argumentsOf(_request), isEmpty);
    });

    testWidgets('turns it on when macOS has given the permission', (
      tester,
    ) async {
      final page = await WritingPage.open(tester);
      final settings = await SharedPreferences.getInstance();
      String? waiting;
      page.native.answers[_request] = () {
        waiting = settings.getString(_waitingMode);
        return {'status': 'granted'};
      };

      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');

      expect(waiting, 'fullScreen', reason: 'macOS may restart the app');
      await expectMode(page, 'Full Screen', saved: 'fullScreen');
      expect(page.native.argumentsOf(_request), ['fullScreen']);
      expect(page.native.argumentsOf(_tellNative).last, 'fullScreen');
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('waits while macOS asks', (tester) async {
      final page = await WritingPage.open(
        tester,
        permission: 'promptMayBeVisible',
      );

      await page.choose(screenshotField, 'Around Field');
      await page.press('Enable');

      await expectMode(
        page,
        'Off',
        saved: 'off',
        waiting: 'fieldArea',
        waitingLabel: 'Around Field',
      );
      expect(page.native.argumentsOf(_guide), isEmpty);
    });

    testWidgets('waits beside the guide, and is on when that has helped', (
      tester,
    ) async {
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      final guide = Completer<bool>();
      page.native.answers[_guide] = () => guide.future;

      await page.choose(screenshotField, 'Application');
      await page.press('Enable');
      expect(page.native.argumentsOf(_guide), hasLength(1));
      expect(page.chosen(screenshotField), ['Off']);
      expect(note, findsOneWidget);
      expect(page.status.isScreenshotWaiting, isTrue);
      expect(await page.saved(_waitingMode), 'activeApplication');

      guide.complete(true);
      await tester.pumpAndSettle();
      await expectMode(page, 'Application', saved: 'activeApplication');
      expect(page.native.argumentsOf(_tellNative).last, 'activeApplication');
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
      expect(page.native.argumentsOf(_request), ['activeApplication']);
    });

    testWidgets('waits when the permission is gone', (tester) async {
      final page = await WritingPage.open(tester, saved: {_mode: 'fieldArea'});
      page
        ..permission = 'manualGrantRequired'
        ..native.answers[_guide] = () => false;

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
      expect(page.native.argumentsOf(_request), isEmpty);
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
      page.native.answers[_guide] = () => false;

      await page.press(_help);
      expect(find.text(_question), findsNothing);
      expect(page.native.argumentsOf(_request), ['fullScreen']);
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

    testWidgets('a click on Off takes it back', (tester) async {
      final page = await pumpWaiting(tester);

      await page.choose(screenshotField, 'Off');

      await expectMode(page, 'Off', saved: 'off');
      expect(page.native.argumentsOf(_tellNative).last, 'off');
    });

    testWidgets('another mode can take its place', (tester) async {
      final page = await pumpWaiting(tester);
      page.native.answers[_guide] = () => false;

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
    final guide = Completer<bool>();
    page.native.answers[_guide] = () => guide.future;
    final mode = tester.getCenter(page.choice(screenshotField, 'Application'));
    await tester.tapAt(mode);
    await tester.tapAt(mode);
    await tester.pumpAndSettle();
    expect(find.text(_question), findsOneWidget);
    await page.press('Enable');

    // The note has a button for the same, and the guide is still open.
    await tester.tap(find.text(_help));
    await tester.tap(find.text(_help));
    await page.choose(screenshotField, 'Off');

    expect(page.native.argumentsOf(_request), hasLength(1));
    expect(page.native.argumentsOf(_guide), hasLength(1));
    guide.complete(false);
    await tester.pumpAndSettle();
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
      final page = await WritingPage.open(
        tester,
        permission: 'manualGrantRequired',
      );
      final guide = Completer<bool>();
      page.native.answers[_guide] = () => guide.future;
      await page.choose(screenshotField, 'Full Screen');
      await page.press('Enable');
      page.section.value = SettingsSectionId.shortcuts;
      await tester.pumpAndSettle();
      expect(page.status.isScreenshotWaiting, isTrue);

      guide.complete(true);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(await page.saved(_mode), 'fullScreen');
      expect(await page.saved(_waitingMode), isNull);
      expect(page.native.argumentsOf(_tellNative).last, 'fullScreen');
      expect(page.status.isScreenshotWaiting, isFalse);
    });

    testWidgets('no message comes', (tester) async {
      final page = await WritingPage.open(tester);
      final answer = Completer<Object?>();
      page.native.answers[_request] = () => answer.future;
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
    for (final method in [_check, _request, _guide, _tellNative]) {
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
      ..[_request] = () => {'status': 'granted'};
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
