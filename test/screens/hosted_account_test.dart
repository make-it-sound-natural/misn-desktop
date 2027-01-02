import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/hosted_error.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_gate.dart';
import 'package:make_it_sound_natural/screens/settings/account_section.dart';
import 'package:make_it_sound_natural/screens/settings/advanced_section.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider_section.dart';
import 'package:make_it_sound_natural/screens/settings/writing_section.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/hosted_account_rows.dart';
import 'package:make_it_sound_natural/widgets/hosted_route_choice.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(MethodChannelMethods.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late HostedAccount account;
  final service = ShortcutService();
  final calls = <MethodCall>[];
  var revision = 0;
  Map<String, Object?> snapshot({
    String mode = 'misn',
    String status = 'signedIn',
    int? count,
    int limit = 10,
    String? date,
    String? error,
    String? plan,
    bool trialStarted = false,
  }) => {
    'mode': mode,
    'generation': 1,
    'revision': ++revision,
    'status': status,
    'baseURL': 'https://misn.invalid',
    'error': error,
    'plan': plan,
    'trialStarted': trialStarted,
    if (status == 'signedIn') 'email': '${'name.' * 12}@example.net',
    if (count != null)
      'quota': {'limit': limit, 'remaining': count, 'resetAt': date},
  };

  setUp(() {
    calls.clear();
    revision = 0;
    SharedPreferences.setMockInitialValues({});
    account = HostedAccount();
    service.account = account;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case MethodChannelMethods.exchangeOtt:
          return snapshot(count: 10);
        case MethodChannelMethods.refreshAccount:
          return snapshot(count: 1, limit: 2);
        case MethodChannelMethods.logout:
          return snapshot(mode: 'byok', status: 'signedOut');
        case MethodChannelMethods.selectMode:
          return snapshot(mode: call.arguments! as String, count: 9);
        case MethodChannelMethods.checkAccessibilityPermissions:
          return false;
        case MethodChannelMethods.generateVariants:
          account.applySnapshot(snapshot(count: 9));
          return '---BALANCED---\nOne\n'
              '---CASUAL---\nTwo\n'
              '---FORMAL---\nThree\n'
              '---CONCISE---\nFour';
        default:
          return null;
      }
    });
  });
  tearDown(() {
    service.account = null;
    account.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> show(
    WidgetTester tester,
    Widget home, {
    String locale = 'en',
  }) async {
    tester.view
      ..physicalSize = const Size(1180, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('rewrites after skipping permissions', (tester) async {
    account.applySnapshot(snapshot(mode: 'undecided', status: 'signedOut'));
    await show(tester, const OnboardingGate());
    for (final step in [
      'onboarding-continue',
      'onboarding-accessibility-skip',
      'onboarding-skip-optional',
      'onboarding-complete',
    ]) {
      expect(
        find.text(
          'App context and screenshot context work only with your own key.',
        ),
        step == 'onboarding-skip-optional' ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.byKey(Key(step)));
      await tester.pumpAndSettle();
    }
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('misn-sign-in')), findsNothing);
    expect(find.byKey(const Key('home-account')), findsOneWidget);
    expect(find.text('Choose Target Language'), findsNothing);
    final field = find.descendant(
      of: find.byKey(const Key('rewrite-source')),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'draft');
    await account.cancelSignIn();
    await account.exchange('fake');
    await tester.pumpAndSettle();
    expect(find.text('draft'), findsOneWidget);
    expect(find.byKey(const Key('rewrite-context')), findsNothing);
    expect(calls.where((call) => call.method == 'generateVariants'), isEmpty);
    expect(calls.where((call) => call.method == 'getStoredApiKey'), isEmpty);
    await tester.tap(find.byKey(const Key('rewrite-process')));
    await tester.pumpAndSettle();
    for (final text in ['One', 'Two', 'Three', 'Four']) {
      expect(find.text(text), findsWidgets);
    }
    expect(
      calls.where((call) => call.method == 'generateVariants'),
      hasLength(1),
    );
    expect(find.textContaining('9 of 10'), findsOneWidget);
    final copied = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final values = call.arguments as Map<Object?, Object?>;
        copied.add(values['text']! as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final copy = find.byTooltip('Copy');
    expect(copy, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      await tester.ensureVisible(copy.at(i));
      await tester.tap(copy.at(i));
      await tester.pumpAndSettle();
    }
    expect(copied, ['One', 'Two', 'Three', 'Four']);
    expect(
      calls.where((call) => call.method == 'generateVariants'),
      hasLength(1),
    );
  });

  testWidgets('shares quota between screens', (tester) async {
    account.applySnapshot(snapshot());
    await show(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              HostedAccountRows(account: account),
            ],
          ),
        ),
      ),
    );
    expect(find.textContaining('0 of'), findsNothing);
    for (final count in [10, 9]) {
      account.applySnapshot(snapshot(count: count));
      await tester.pumpAndSettle();
      expect(find.textContaining('$count of 10'), findsOneWidget);
    }
    account.applySnapshot(
      snapshot(count: 0, limit: 2, date: '2027-01-13T00:10:00.000Z'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('0 of 2'), findsOneWidget);
    expect(find.byKey(const Key('misn-reset')), findsOneWidget);
    await tester.tap(find.byKey(const Key('misn-refresh')).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 2'), findsOneWidget);
    expect(find.byKey(const Key('misn-reset')), findsNothing);
    account.applySnapshot(snapshot(mode: 'byok', count: 1, limit: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('misn-logout')).first);
    await tester.pumpAndSettle();
    expect(account.signedIn, isFalse);
    expect(account.mode, ProcessingMode.byok);
    account.applySnapshot(snapshot(status: 'signedOut', error: 'unauthorized'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('misn-sign-in')), findsOneWidget);
  });

  group('The page Account', () {
    final signIn = find.byKey(const Key('misn-sign-in'));
    final ownKey = find.byKey(const Key('misn-byok'));
    final use = find.byKey(const Key('misn-use'));
    final balance = find.byKey(const Key('misn-remaining'));
    const loss = 'Unused trial rewrites are lost when you sign in.';
    const unsaved =
        'Could not save or read the session in Keychain. Try again.';

    Future<void> showPage(
      WidgetTester tester,
      Map<Object?, Object?> state,
    ) async {
      account.applySnapshot(state);
      await show(
        tester,
        const Scaffold(
          body: SingleChildScrollView(child: AccountSettingsSection()),
        ),
      );
    }

    int callsOf(String method) =>
        calls.where((call) => call.method == method).length;

    testWidgets('the page of a guest tells what sign-in costs', (
      tester,
    ) async {
      await showPage(tester, snapshot(status: 'guest'));

      expect(find.text('Guest access'), findsOneWidget);
      expect(find.text('Trial on this Mac'), findsOneWidget);
      expect(find.text('10 of 10 remaining'), findsOneWidget);
      expect(find.text(loss), findsOneWidget);
      expect(find.text('10 rewrites every 7 days'), findsOneWidget);
      expect(signIn, findsOneWidget);
      expect(ownKey, findsOneWidget);
      expect(use, findsNothing);
    });

    testWidgets('the page of an account tells its plan and its limit', (
      tester,
    ) async {
      await showPage(tester, snapshot(count: 3, limit: 7, plan: 'free'));

      expect(find.textContaining('@example.net'), findsOneWidget);
      expect(find.text('Free plan'), findsOneWidget);
      expect(find.text('3 of 7 remaining'), findsOneWidget);
      expect(find.textContaining('7 rewrites every 7 days'), findsOneWidget);
      expect(find.text(loss), findsNothing);
      expect(signIn, findsNothing);

      account.applySnapshot(snapshot(count: 3, plan: 'team'));
      await tester.pumpAndSettle();
      expect(find.text('team'), findsOneWidget);
    });

    testWidgets('the page after sign-out offers sign-in without new tries', (
      tester,
    ) async {
      await showPage(tester, snapshot(status: 'signedOut'));

      expect(signIn, findsOneWidget);
      expect(ownKey, findsOneWidget);
      expect(find.text(loss), findsNothing);
      expect(find.textContaining('every 7 days'), findsNothing);
      expect(balance, findsNothing);
    });

    testWidgets('a pending deletion can be repeated', (tester) async {
      await showPage(tester, snapshot(status: 'deletion'));

      expect(find.text(unsaved), findsOneWidget);
      expect(signIn, findsNothing);
      expect(ownKey, findsNothing);
      await tester.tap(find.text('Retry deletion'));
      await tester.pumpAndSettle();
      expect(callsOf(MethodChannelMethods.logout), 1);
    });

    testWidgets('an unread Keychain can be read again', (tester) async {
      await showPage(tester, snapshot(status: 'unknown', error: 'keychain'));

      expect(find.text(unsaved), findsOneWidget);
      expect(signIn, findsNothing);
      expect(ownKey, findsOneWidget);
      expect(balance, findsNothing);

      account.applySnapshot(
        snapshot(status: 'unknown', error: 'keychain', mode: 'byok'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('misn-refresh')));
      await tester.pumpAndSettle();
      expect(callsOf(MethodChannelMethods.refreshAccount), 1);
    });

    testWidgets('the page shows an error in every state', (tester) async {
      await showPage(
        tester,
        snapshot(status: 'signedOut', error: 'unconfirmed'),
      );
      expect(
        find.text(
          'Signed out locally. Server sign-out could not be confirmed.',
        ),
        findsOneWidget,
      );

      account.applySnapshot(
        snapshot(
          status: 'guest',
          trialStarted: true,
          count: 4,
          error: 'unavailable',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('4 of 10 remaining'), findsOneWidget);
      expect(find.textContaining('MISN is unavailable'), findsOneWidget);

      account.applySnapshot(
        snapshot(status: 'guest', trialStarted: true, error: 'guest'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Guest access is temporarily unavailable'),
        findsOneWidget,
      );
      expect(balance, findsNothing);
    });

    testWidgets('the page shows a sign-in that goes on', (tester) async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      messenger.setMockMethodCallHandler(launcher, (_) async => true);
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      await showPage(tester, snapshot(status: 'guest'));

      await tester.runAsync(() async {
        await tester.tap(signIn);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.text('Finish signing in in your browser.'), findsOneWidget);
      expect(signIn, findsNothing);

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('misn-cancel')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(signIn, findsOneWidget);
      expect(callsOf(MethodChannelMethods.exchangeOtt), 0);
    });

    testWidgets('a failed sign-in advises to check the network', (
      tester,
    ) async {
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      messenger.setMockMethodCallHandler(launcher, (_) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      final network = find.text(
        'Check your internet connection and try again.',
      );
      final checkBalance = find.textContaining('Check your balance');
      await showPage(tester, snapshot(status: 'guest'));

      // The browser does not open.
      await tester.runAsync(() async {
        await tester.tap(signIn);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(account.error, HostedError.unavailable);
      expect(network, findsOneWidget);
      expect(checkBalance, findsNothing);

      // The balance is read when the user comes back from the browser.
      account.applySnapshot(snapshot(status: 'guest', count: 2));
      await tester.pumpAndSettle();
      expect(network, findsOneWidget);

      // The balance cannot be read later.
      account.applySnapshot(snapshot(status: 'guest', error: 'unavailable'));
      await tester.pumpAndSettle();
      expect(checkBalance, findsOneWidget);
      expect(network, findsNothing);

      // The server does not answer the exchange.
      messenger.setMockMethodCallHandler(channel, (call) async {
        final failed = snapshot(status: 'guest', error: 'unavailable');
        account.applySnapshot(failed);
        await tester.pump();
        expect(checkBalance, findsNothing);
        return failed;
      });
      await account.exchange('fake');
      await tester.pumpAndSettle();
      expect(network, findsOneWidget);
      expect(checkBalance, findsNothing);
    });

    testWidgets('a failed sign-in keeps the words of other errors', (
      tester,
    ) async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => snapshot(status: 'unknown', error: 'keychain'),
      );
      await showPage(tester, snapshot(status: 'guest'));

      await account.exchange('fake');
      await tester.pumpAndSettle();
      expect(find.text(unsaved), findsOneWidget);
    });

    testWidgets('a failed sign-in changes no words elsewhere', (tester) async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => snapshot(status: 'guest', error: 'unavailable'),
      );
      await account.exchange('fake');

      for (final part in [
        HostedRouteChoice(account: account),
        const AiProviderSettingsSection(),
      ]) {
        await show(tester, Scaffold(body: SingleChildScrollView(child: part)));
        expect(
          find.textContaining('Check your balance'),
          findsOneWidget,
          reason: '${part.runtimeType}',
        );
      }
    });

    testWidgets('off the MISN route nothing is being checked', (tester) async {
      await showPage(tester, snapshot(mode: 'byok'));
      expect(find.text('Checking balance…'), findsNothing);
      expect(find.textContaining('remaining'), findsNothing);
      expect(ownKey, findsNothing);
      expect(find.byKey(const Key('misn-refresh')), findsNothing);

      account.applySnapshot(snapshot(mode: 'byok', count: 6));
      await tester.pumpAndSettle();
      expect(find.text('6 of 10 remaining'), findsOneWidget);

      await tester.tap(use);
      await tester.pumpAndSettle();
      expect(account.mode, ProcessingMode.misn);
      expect(use, findsNothing);

      account.applySnapshot(snapshot());
      await tester.pumpAndSettle();
      expect(find.text('Checking balance…'), findsOneWidget);
    });
  });

  testWidgets('the settings tell what MISN does not use', (tester) async {
    const context =
        'App context and screenshot context work only with your own key.';
    const prompt = 'The custom prompt works only with your own key.';
    const records = "the model's answers";
    for (final (mode, isOwn) in [('misn', false), ('byok', true)]) {
      account.applySnapshot(snapshot(mode: mode, status: 'guest'));
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              key: ValueKey(mode),
              children: const [
                WritingSettingsSection(),
                AdvancedSettingsSection(),
              ],
            ),
          ),
        ),
      );
      final onlyMisn = isOwn ? findsNothing : findsOneWidget;
      expect(find.text(context), onlyMisn);
      expect(find.text(prompt), onlyMisn);
      expect(find.text('Edit'), isOwn ? findsOneWidget : findsNothing);
      // The switch covers later rewrites with an own key on both routes.
      expect(find.textContaining(records), findsOneWidget);
      expect(find.textContaining('MISN rewrites are excluded'), onlyMisn);
    }
  });

  testWidgets('AI Provider changes the route only by its button', (
    tester,
  ) async {
    account.applySnapshot(snapshot(status: 'guest'));
    await show(
      tester,
      const Scaffold(
        body: SingleChildScrollView(child: AiProviderSettingsSection()),
      ),
    );
    expect(
      find.text('With your own key, text goes directly to the provider.'),
      findsOneWidget,
    );
    expect(find.text('Guest access'), findsNothing);
    expect(calls.map((call) => call.method), isNot(contains('selectMode')));

    await tester.tap(find.byKey(const Key('misn-byok')));
    await tester.pumpAndSettle();
    expect(account.mode, ProcessingMode.byok);
    expect(find.byKey(const Key('misn-byok')), findsNothing);
  });

  /// A native side that has no account and changes nothing but the mode.
  void answerAsGuest() =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          MethodChannelMethods.selectMode => snapshot(
            mode: call.arguments! as String,
            status: 'guest',
          ),
          MethodChannelMethods.refreshAccount => snapshot(status: 'guest'),
          MethodChannelMethods.checkAccessibilityPermissions => false,
          _ => null,
        };
      });

  List<Object?> selections() => [
    for (final call in calls)
      if (call.method == MethodChannelMethods.selectMode) call.arguments,
  ];

  testWidgets('a shortcut without a route leads to the choice', (
    tester,
  ) async {
    answerAsGuest();
    account.applySnapshot(snapshot(mode: 'undecided', status: 'guest'));
    await show(tester, const HomeScreen());

    await messenger.handlePlatformMessage(
      MethodChannelMethods.channelName,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall(MethodChannelMethods.onRewriteFailed, {
          'reason': 'setup',
          'message': '',
        }),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();

    final page = find.byType(AiProviderSettingsSection);
    for (final button in ['misn-use', 'misn-byok']) {
      expect(
        find.descendant(of: page, matching: find.byKey(Key(button))),
        findsOneWidget,
      );
    }
    expect(selections(), isEmpty);
  });

  testWidgets('finishing onboarding selects MISN once', (tester) async {
    for (final (mode, selected) in [
      ('undecided', ['misn']),
      ('byok', <String>[]),
    ]) {
      calls.clear();
      SharedPreferences.setMockInitialValues({
        'onboarding_required_setup_completed': true,
        'target_profile_selection_confirmed': true,
        'target_profile_selected_id': 'americanEnglish',
      });
      answerAsGuest();
      account.applySnapshot(snapshot(mode: mode, status: 'guest'));
      await show(tester, OnboardingGate(key: ValueKey(mode)));
      for (final step in [
        'onboarding-continue',
        'onboarding-accessibility-skip',
        'onboarding-skip-optional',
        'onboarding-complete',
      ]) {
        final button = find.byKey(Key(step));
        if (button.evaluate().isEmpty) continue;
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(selections(), selected);
      expect(
        calls.where((call) => call.method == 'refreshAccount'),
        hasLength(selected.length),
      );
      expect(await OnboardingService().shouldShowOnboarding(), isFalse);
    }
  });

  testWidgets('Continue on the first step accepts the notice', (tester) async {
    answerAsGuest();
    account.applySnapshot(snapshot(mode: 'undecided', status: 'guest'));
    await show(tester, const OnboardingGate());
    expect(find.byKey(const Key('notice-privacy')), findsOneWidget);
    int accepted() => calls
        .where((call) => call.method == MethodChannelMethods.acceptNotice)
        .length;
    expect(accepted(), 0);

    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();
    expect(accepted(), 1);
    expect(find.byKey(const Key('notice-privacy')), findsNothing);
    expect(selections(), isEmpty);
  });

  testWidgets('the first step promises free rewrites only to a new guest', (
    tester,
  ) async {
    account.applySnapshot(snapshot(mode: 'undecided', status: 'guest'));
    await show(tester, const OnboardingGate());
    final promise = find.text('10 free rewrites without registration.');
    expect(promise, findsOneWidget);

    for (final state in [
      snapshot(mode: 'undecided', status: 'guest', trialStarted: true),
      snapshot(mode: 'undecided', status: 'signedOut'),
      snapshot(mode: 'undecided'),
      snapshot(mode: 'undecided', status: 'unknown'),
    ]) {
      account.applySnapshot(state);
      await tester.pumpAndSettle();
      expect(promise, findsNothing, reason: '${state['status']}');
      expect(find.byKey(const Key('notice-privacy')), findsOneWidget);
    }
  });

  testWidgets('an existing user is asked to choose', (tester) async {
    SharedPreferences.setMockInitialValues({
      OnboardingService.completedKey: true,
    });
    answerAsGuest();
    account.applySnapshot(snapshot(mode: 'undecided', status: 'guest'));
    await show(tester, const OnboardingGate());

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Choose how to rewrite'), findsOneWidget);
    expect(find.byKey(const Key('misn-byok')), findsOneWidget);
    expect(selections(), isEmpty);

    await tester.tap(find.byKey(const Key('misn-use')));
    await tester.pumpAndSettle();
    expect(selections(), ['misn']);
    expect(find.text('Choose how to rewrite'), findsNothing);
  });

  testWidgets('the balance in the header leads to the account', (
    tester,
  ) async {
    account.applySnapshot(snapshot(status: 'guest'));
    await show(tester, const HomeScreen());

    await tester.tap(find.byKey(const Key('home-account')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountSettingsSection), findsOneWidget);
  });

  testWidgets('restores direct provider settings', (tester) async {
    final original = <String, Object>{
      'api_provider': 'custom',
      'openai_model': 'custom-model',
      'custom_prompt': 'instruction',
      'target_profile_selected_id': 'german',
      'target_profile_selection_confirmed': true,
      'user_context': 'context',
      'rewrite_source_field_share': 0.6,
      'default_variant': 'Formal',
    };
    SharedPreferences.setMockInitialValues(original);
    account.applySnapshot(snapshot(count: 1));
    await show(tester, const HomeScreen());
    expect(find.byKey(const Key('rewrite-context')), findsNothing);
    await account.select(ProcessingMode.byok);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rewrite-context')), findsOneWidget);
    await account.select(ProcessingMode.misn);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    for (final entry in original.entries) {
      expect(prefs.get(entry.key), entry.value);
    }
  });

  for (final language in ['ru', 'en', 'ar']) {
    testWidgets('quota wraps and is announced in $language', (tester) async {
      account.applySnapshot(snapshot(count: 2, limit: 2));
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 490,
              child: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: HostedAccountRows(account: account),
              ),
            ),
          ),
        ),
        locale: language,
      );
      final semantics = tester.ensureSemantics();
      try {
        expect(find.byKey(const Key('misn-logout')), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        account.applySnapshot(snapshot(count: 1, limit: 2));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('misn-remaining')), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }
}
