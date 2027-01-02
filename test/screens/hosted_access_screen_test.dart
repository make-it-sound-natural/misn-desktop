import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/hosted_error.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/screens/home/home_header.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/hosted_access_screen.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider_section.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_window.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(MethodChannelMethods.channelName);
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const byContinue = Key('access-continue');
  const bySignIn = Key('access-sign-in');
  const byOwnKey = Key('access-byok');
  const byBack = Key('access-back');
  const byCancel = Key('access-cancel');
  const draftKept = 'Your draft is saved. Signing in does not send it.';

  const usedUp =
      'Your trial rewrites are used up. Sign in with Google to get '
      '10 free rewrites every 7 days.';
  const afterSignIn =
      'After signing in you will see your remaining rewrites and can '
      'continue with the same text.';

  late HostedAccount account;
  late List<MethodCall> calls;
  late bool canOpenBrowser;
  late List<String> opened;
  var revision = 0;

  Map<String, Object?> snapshot({
    String mode = 'misn',
    String status = 'guest',
    int? count,
    String? date,
    String? error,
    String notice = 'privacy',
  }) => {
    'mode': mode,
    'generation': 1,
    'revision': ++revision,
    'status': status,
    'baseURL': 'https://misn.invalid',
    'error': error,
    'notice': notice,
    'trialStarted': count != null,
    if (count != null)
      'quota': {'limit': 10, 'remaining': count, 'resetAt': date},
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    opened = [];
    canOpenBrowser = true;
    revision = 0;
    account = HostedAccount();
    ShortcutService().account = account;
    messenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          MethodChannelMethods.exchangeOtt => snapshot(
            status: 'signedIn',
            count: 10,
          ),
          MethodChannelMethods.selectMode => snapshot(
            mode: call.arguments! as String,
          ),
          MethodChannelMethods.acceptNotice ||
          MethodChannelMethods.cancelSignIn => snapshot(),
          MethodChannelMethods.checkAccessibilityPermissions => true,
          _ => null,
        };
      })
      ..setMockMethodCallHandler(launcher, (call) async {
        if (call.method != 'launch') return null;
        final values = call.arguments as Map<Object?, Object?>;
        opened.add(Uri.parse(values['url']! as String).path);
        return canOpenBrowser;
      });
  });

  tearDown(() {
    dismissAppToast();
    ShortcutService().account = null;
    account.dispose();
    messenger
      ..setMockMethodCallHandler(channel, null)
      ..setMockMethodCallHandler(launcher, null);
  });

  int callsOf(String method) =>
      calls.where((call) => call.method == method).length;

  /// The page of a sign-in that goes on never comes to rest.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Taps what opens or closes the port for the browser.
  Future<void> tapForPort(WidgetTester tester, Key key) async {
    await tester.runAsync(() async {
      await tester.tap(find.byKey(key));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  Future<void> report(String method, Map<String, Object?> values) =>
      messenger.handlePlatformMessage(
        MethodChannelMethods.channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, {
            'mode': 'misn',
            'generation': 1,
            'provider': 'misn',
            ...values,
          }),
        ),
        (_) {},
      );

  /// A shortcut that brings [text] and is refused for this [reason].
  Future<void> refuseShortcut(
    WidgetTester tester, {
    required String reason,
    String text = 'selection',
    String run = 'A',
  }) async {
    await report(MethodChannelMethods.onTextCaptured, {
      'runId': run,
      'value': text,
    });
    await report(MethodChannelMethods.onRewriteStopped, {'runId': run});
    await report(MethodChannelMethods.onRewriteFailed, {
      'runId': run,
      'reason': reason,
      'message': '',
    });
    await settle(tester);
  }

  Future<void> showHome(
    WidgetTester tester,
    Map<Object?, Object?> state,
  ) async {
    account.applySnapshot(state);
    await pumpAppWindow(tester, const HomeScreen());
    await tester.pumpAndSettle();
  }

  Finder textInEditor(String text) => find.descendant(
    of: find.byKey(const Key('rewrite-source')),
    matching: find.text(text),
  );

  final page = find.byType(HostedAccessScreen);

  testWidgets('every refusal has its page', (tester) async {
    final reason = ValueNotifier(RewriteFailureReason.misnTerms);
    addTearDown(reason.dispose);
    account.applySnapshot(snapshot());
    await pumpAppWindow(
      tester,
      HostedAccessScreen(account: account, reason: reason, onUseOwnKey: () {}),
    );

    Set<Key> buttons() => {
      for (final key in [byContinue, bySignIn, byOwnKey, byBack, byCancel])
        if (find.byKey(key).evaluate().isNotEmpty) key,
    };
    final all = {bySignIn, byOwnKey, byBack};
    final date = DateTime(2027, 1, 13, 12).toUtc().toIso8601String();
    final pages = [
      (
        RewriteFailureReason.misnTerms,
        snapshot(),
        ['Before your first rewrite'],
        {byContinue, byBack},
      ),
      (
        RewriteFailureReason.misnQuota,
        snapshot(count: 0),
        [
          '10 more free rewrites',
          usedUp,
          draftKept,
        ],
        all,
      ),
      (
        RewriteFailureReason.misnQuota,
        snapshot(status: 'signedIn', count: 0),
        ['7-day limit reached', 'No MISN rewrites left', draftKept],
        {byOwnKey, byBack},
      ),
      (
        RewriteFailureReason.misnSignIn,
        snapshot(status: 'signedOut'),
        [
          'Sign in to continue',
          afterSignIn,
          draftKept,
        ],
        all,
      ),
      (
        RewriteFailureReason.misnGuest,
        snapshot(),
        [
          'Guest access is temporarily unavailable',
          'Unused trial rewrites are lost when you sign in.',
          draftKept,
        ],
        all,
      ),
    ];
    for (final (why, state, words, actions) in pages) {
      account.applySnapshot(state);
      reason.value = why;
      await tester.pumpAndSettle();
      for (final text in words) {
        expect(find.text(text), findsOneWidget, reason: '$why: $text');
      }
      expect(buttons(), actions, reason: '$why');
    }

    account.applySnapshot(snapshot(status: 'signedIn', count: 0, date: date));
    reason.value = RewriteFailureReason.misnQuota;
    await tester.pumpAndSettle();
    expect(find.textContaining('Jan 13'), findsOneWidget);
    expect(find.text('No MISN rewrites left'), findsNothing);
  });

  testWidgets('a closed trial promises nothing new', (tester) async {
    final reason = ValueNotifier(RewriteFailureReason.misnQuota);
    addTearDown(reason.dispose);
    account.applySnapshot(snapshot(status: 'signedOut'));
    await pumpAppWindow(
      tester,
      HostedAccessScreen(account: account, reason: reason, onUseOwnKey: () {}),
    );

    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.textContaining('free rewrites'), findsNothing);
  });

  testWidgets('the notice starts nothing by itself', (tester) async {
    await showHome(tester, snapshot());
    await refuseShortcut(tester, reason: 'misnTerms');
    final terms = find.byKey(const Key('notice-terms'));
    final privacy = find.byKey(const Key('notice-privacy'));
    expect(page, findsOneWidget);
    expect(terms, findsNothing);
    await tester.tap(privacy);
    await tester.pumpAndSettle();
    expect(opened, ['/privacy']);

    account.applySnapshot(snapshot(notice: 'terms'));
    await tester.pumpAndSettle();
    expect(privacy, findsOneWidget);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    expect(opened, ['/privacy', '/terms']);
    expect(callsOf(MethodChannelMethods.acceptNotice), 0);

    await tester.tap(find.byKey(byContinue));
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(callsOf(MethodChannelMethods.acceptNotice), 1);
    expect(textInEditor('selection'), findsOneWidget);
    expect(callsOf(MethodChannelMethods.generateVariants), 0);
  });

  testWidgets('sign-in returns to the same draft', (tester) async {
    await showHome(tester, snapshot(count: 0));
    await refuseShortcut(tester, reason: 'misnQuota');

    canOpenBrowser = false;
    await tapForPort(tester, bySignIn);
    expect(find.text('Could not complete sign-in'), findsOneWidget);
    expect(find.text(draftKept), findsOneWidget);

    canOpenBrowser = true;
    await tapForPort(tester, bySignIn);
    expect(find.text('Finish signing in in your browser.'), findsOneWidget);
    expect(find.byKey(bySignIn), findsNothing);
    expect(find.byKey(byBack), findsNothing);

    await tapForPort(tester, byCancel);
    expect(find.text('Could not complete sign-in'), findsNothing);
    expect(find.text('10 more free rewrites'), findsOneWidget);

    await tapForPort(tester, bySignIn);
    await account.exchange('fake');
    await settle(tester);
    expect(page, findsNothing);
    expect(callsOf(MethodChannelMethods.bringToForeground), greaterThan(0));
    expect(
      find.text('You are signed in. Choose Process when you are ready.'),
      findsOneWidget,
    );
    expect(textInEditor('selection'), findsOneWidget);
    expect(callsOf(MethodChannelMethods.generateVariants), 0);
    await tester.runAsync(account.cancelSignIn);
  });

  testWidgets('a failed sign-in says what to do', (tester) async {
    final reason = ValueNotifier(RewriteFailureReason.misnQuota);
    addTearDown(reason.dispose);
    account.applySnapshot(snapshot(count: 0));
    await pumpAppWindow(
      tester,
      HostedAccessScreen(account: account, reason: reason, onUseOwnKey: () {}),
    );
    canOpenBrowser = false;
    await tapForPort(tester, bySignIn);
    const checkNetwork = 'Check your internet connection and try again.';
    expect(account.error, HostedError.unavailable);
    expect(find.text(checkNetwork), findsOneWidget);

    for (final (error, text) in [
      ('timeout', checkNetwork),
      (
        'keychain',
        'Could not save or read the session in Keychain. Try again.',
      ),
    ]) {
      account.applySnapshot(snapshot(count: 0, error: error));
      await settle(tester);
      expect(find.text(text), findsOneWidget, reason: error);
    }
  });

  testWidgets('a sign-in from the settings returns to the editor', (
    tester,
  ) async {
    await showHome(tester, snapshot());
    await tester.tap(find.byKey(const Key('home-account')));
    await tester.pumpAndSettle();
    await tapForPort(tester, const Key('misn-sign-in'));
    expect(find.byType(SettingsScreen), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await account.exchange('fake');
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    final news = find.textContaining('You are signed in');
    expect(news, findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(news, findsOneWidget);
    await tester.runAsync(account.cancelSignIn);
  });

  testWidgets('a sign-in with an own key changes nothing else', (tester) async {
    SharedPreferences.setMockInitialValues({
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'britishEnglish',
    });
    await showHome(tester, snapshot(mode: 'byok', status: 'signedOut'));
    await tester.tap(find.byKey(const Key('home-openSettings')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      unawaited(account.signIn(browserText: ''));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    expect(account.signingIn, isTrue);

    account.applySnapshot(
      snapshot(mode: 'byok', status: 'signedIn', count: 10),
    );
    await settle(tester);

    expect(callsOf(MethodChannelMethods.bringToForeground), 1);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.textContaining('You are signed in'), findsNothing);
    await tester.runAsync(account.cancelSignIn);
  });

  testWidgets('a session that has ended leads to the sign-in', (tester) async {
    await showHome(tester, snapshot(status: 'signedIn', count: 2));
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != MethodChannelMethods.generateVariants) return null;
      // Native signs the user out first, on the same route.
      account.applySnapshot(snapshot(status: 'signedOut'));
      throw PlatformException(
        code: 'API_ERROR',
        details: {'reason': 'misnSignIn', 'message': ''},
      );
    });
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('rewrite-source')),
        matching: find.byType(TextField),
      ),
      'draft',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('rewrite-process')));
    await settle(tester);

    expect(page, findsOneWidget);
    expect(find.text('Sign in to continue'), findsOneWidget);
  });

  testWidgets('the own key opens AI Provider', (tester) async {
    await showHome(tester, snapshot(count: 0));
    await refuseShortcut(tester, reason: 'misnQuota');

    await tester.tap(find.byKey(byOwnKey));
    await tester.pumpAndSettle();
    expect(account.mode, ProcessingMode.byok);
    expect(page, findsNothing);
    expect(find.byType(AiProviderSettingsSection), findsOneWidget);
  });

  testWidgets('a shortcut brings its text and the page', (tester) async {
    await showHome(tester, snapshot(count: 0));
    await tester.tap(find.byKey(const Key('home-account')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await refuseShortcut(tester, reason: 'misnQuota');
    expect(page, findsOneWidget);
    expect(find.text('10 more free rewrites'), findsOneWidget);

    await refuseShortcut(
      tester,
      reason: 'misnGuest',
      text: 'another',
      run: 'B',
    );
    expect(page, findsOneWidget);
    expect(
      find.text('Guest access is temporarily unavailable'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(byBack));
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(HomeHeader), findsOneWidget);
    expect(textInEditor('another'), findsOneWidget);
  });

  testWidgets('an unread Keychain leads to the account', (tester) async {
    await showHome(tester, snapshot(status: 'unknown', error: 'keychain'));
    await refuseShortcut(tester, reason: 'misnKeychain');
    expect(page, findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(AppToast),
        matching: find.text('Account'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('misn-refresh')), findsOneWidget);
  });

  testWidgets('Escape closes, and the page fits', (tester) async {
    await showHome(tester, snapshot(count: 0));
    await refuseShortcut(tester, reason: 'misnQuota');
    await tapForPort(tester, bySignIn);
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    expect(account.signingIn, isFalse);
    expect(page, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(textInEditor('selection'), findsOneWidget);

    for (final locale in ['ru', 'ar']) {
      for (final why in [
        RewriteFailureReason.misnTerms,
        RewriteFailureReason.misnQuota,
        RewriteFailureReason.misnSignIn,
        RewriteFailureReason.misnGuest,
      ]) {
        final reason = ValueNotifier(why);
        addTearDown(reason.dispose);
        account.applySnapshot(snapshot(count: 0, notice: 'terms'));
        await pumpAppWindow(
          tester,
          HostedAccessScreen(
            key: UniqueKey(),
            account: account,
            reason: reason,
            onUseOwnKey: () {},
          ),
          size: const Size(980, 600),
          locale: Locale(locale),
          inApp: (pages) => Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.6)),
              child: pages,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$locale $why');
        final back = find.byKey(byBack);
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        expect(back.hitTestable(), findsOneWidget, reason: '$locale $why');
      }
    }
  });
}
