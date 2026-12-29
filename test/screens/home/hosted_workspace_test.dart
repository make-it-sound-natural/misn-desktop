import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_workspace.dart';
import 'package:make_it_sound_natural/screens/home/run_button.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';

import 'home_test_support.dart';

void main() {
  late TestRewrite test;
  late HostedAccount account;
  var revision = 0;

  void show(
    String status, {
    int? remaining,
    String mode = 'misn',
    bool isConfirmed = true,
  }) => account.applySnapshot({
    'revision': ++revision,
    'generation': 1,
    'mode': mode,
    'configured': isConfirmed,
    'status': status,
    'trialStarted': remaining != null,
    if (remaining != null) 'quota': {'limit': 10, 'remaining': remaining},
  });

  Future<void> pumpWorkspace(WidgetTester tester) async {
    test = await TestRewrite.create();
    account = HostedAccount();
    ShortcutService().account = account;
    addTearDown(() {
      ShortcutService().account = null;
      account.dispose();
    });
    show('guest');
    final contextText = TextEditingController();
    addTearDown(contextText.dispose);
    await pumpInApp(
      tester,
      Scaffold(
        body: RewriteWorkspace(
          rewrite: test.controller,
          settings: test.settings,
          source: test.source,
          contextText: contextText,
          onContextChanged: () {},
          onClearContext: contextText.clear,
          onCheckKey: () {},
        ),
      ),
      size: const Size(1140, 644),
    );
    await tester.pumpAndSettle();
  }

  bool canRun(WidgetTester tester) =>
      tester.widget<RunButton>(find.byType(RunButton)).onPressed != null;

  testWidgets('the button waits only for text and for the mode', (
    tester,
  ) async {
    await pumpWorkspace(tester);
    expect(canRun(tester), isFalse);

    test.source.text = 'text';
    for (final (status, remaining) in [
      ('guest', null),
      ('guest', 0),
      ('signedIn', 0),
      ('signedOut', null),
      ('unknown', null),
    ]) {
      show(status, remaining: remaining);
      await tester.pumpAndSettle();
      expect(canRun(tester), isTrue, reason: '$status $remaining');
    }

    show('guest', isConfirmed: false);
    await tester.pumpAndSettle();
    expect(canRun(tester), isFalse);
    show('guest', mode: 'undecided');
    await tester.pumpAndSettle();
    expect(canRun(tester), isFalse);

    show('guest');
    test.source.text = '  ';
    await tester.pumpAndSettle();
    expect(canRun(tester), isFalse);
  });

  testWidgets('the empty page says what to paste', (tester) async {
    await pumpWorkspace(tester);
    expect(
      find.textContaining('Paste text for four rewrites in English'),
      findsOneWidget,
    );
  });

  testWidgets('offers the previous draft', (tester) async {
    await pumpWorkspace(tester);
    final previous = find.byKey(const Key('rewrite-previous-draft'));
    test.controller.start();
    test.source.text = 'my draft';
    await tester.pumpAndSettle();
    expect(previous, findsNothing);

    await test.native.report(MethodChannelMethods.onTextCaptured, {
      'runId': 'A',
      'mode': 'misn',
      'generation': 1,
      'provider': 'misn',
      'value': 'selection',
    });
    await test.native.report(MethodChannelMethods.onRewriteStopped, {
      'runId': 'A',
      'mode': 'misn',
      'generation': 1,
      'provider': 'misn',
    });
    await tester.pumpAndSettle();
    expect(test.source.text, 'selection');

    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(test.source.text, 'my draft');
    expect(previous, findsNothing);
  });
}
