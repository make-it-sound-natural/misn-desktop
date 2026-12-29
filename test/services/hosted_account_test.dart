import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(MethodChannelMethods.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('reconciles lost mode reply', () async {
    final read = Completer<Map<String, Object>>();
    final account = HostedAccount();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'configureMode') {
        return {'mode': 'byok', 'revision': 1};
      }
      if (call.method == 'getAccount') return read.future;
      throw PlatformException(code: 'lost');
    });
    await account.configure(ProcessingMode.byok);
    final change = account.select(ProcessingMode.misn);
    expect(account.ready, isFalse);
    read.complete({'mode': 'misn', 'revision': 3});
    await change;
    account.applySnapshot({'mode': 'byok', 'revision': 2});
    expect(account.mode, ProcessingMode.misn);
    expect(account.ready, isTrue);
    await account.select(ProcessingMode.byok);
    expect(account.mode, ProcessingMode.misn);
  });

  test('blocks unconfirmed routes', () async {
    final account = HostedAccount();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'configureMode') {
        return {'mode': 'misn', 'revision': 1};
      }
      throw PlatformException(code: 'offline');
    });
    await account.configure(ProcessingMode.misn);
    await account.select(ProcessingMode.byok);
    expect(account.ready, isFalse);
  });

  var revision = 0;
  HostedAccount accountWith({
    required String status,
    String mode = 'misn',
    int? remaining,
    bool trialStarted = false,
    String? error,
    String? notice,
    String? email,
  }) => HostedAccount()
    ..applySnapshot({
      'mode': mode,
      'revision': ++revision,
      'status': status,
      'trialStarted': trialStarted,
      'error': error,
      'notice': notice,
      'email': email,
      if (remaining != null) 'quota': {'limit': 5, 'remaining': remaining},
    });

  test('shows the starting balance only before the trial starts', () {
    final fresh = accountWith(status: 'guest');
    expect(fresh.remaining, AppDefaults.hostedGuestLimit);
    expect(fresh.limit, AppDefaults.hostedGuestLimit);

    final unread = [
      accountWith(status: 'guest', trialStarted: true),
      accountWith(status: 'unknown'),
      accountWith(status: 'signedOut'),
      accountWith(status: 'signedIn'),
    ];
    for (final account in unread) {
      expect(account.remaining, isNull);
      expect(account.limit, isNull);
    }

    final read = accountWith(status: 'guest', trialStarted: true, remaining: 3);
    expect(read.remaining, 3);
    expect(read.limit, 5);
  });

  test('tells loading from failed', () {
    HostedAccount unread(String status, {String mode = 'misn', String? error}) {
      return accountWith(
        status: status,
        mode: mode,
        trialStarted: true,
        error: error,
      );
    }

    for (final status in ['unknown', 'guest', 'signedIn']) {
      final waits = unread(status);
      expect((waits.loading, waits.failed), (true, false), reason: status);
      final fails = unread(status, error: 'unavailable');
      expect((fails.loading, fails.failed), (false, true), reason: status);
      final direct = unread(status, mode: 'byok', error: 'unavailable');
      expect((direct.loading, direct.failed), (false, false), reason: status);
    }
    for (final error in [null, 'unavailable']) {
      final settled = [
        accountWith(status: 'guest', remaining: 0, error: error),
        accountWith(status: 'signedIn', remaining: 1, error: error),
        unread('signedOut', error: error),
        unread('deletion', error: error),
      ];
      for (final account in settled) {
        expect((account.loading, account.failed), (false, false));
      }
    }
  });

  test('using MISN selects it and reads the balance once', () async {
    for (final (status, reads) in [
      ('guest', 1),
      ('signedIn', 1),
      ('unknown', 0),
      ('deletion', 0),
    ]) {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return {'mode': 'misn', 'revision': 1, 'status': status};
      });
      final account = HostedAccount();

      await account.useHosted();
      await pumpEventQueue();

      expect(account.mode, ProcessingMode.misn);
      expect(calls, [
        MethodChannelMethods.selectMode,
        for (var i = 0; i < reads; i++) MethodChannelMethods.refreshAccount,
      ], reason: status);
    }
  });

  test('a failed choice of MISN reads no balance', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      throw PlatformException(code: 'lost');
    });
    final account = HostedAccount();

    await account.useHosted();
    await pumpEventQueue();

    expect(calls, isNot(contains(MethodChannelMethods.refreshAccount)));
  });

  test('knows which notice is on show', () async {
    expect(accountWith(status: 'guest').hasTerms, isFalse);
    expect(accountWith(status: 'guest', notice: 'privacy').hasTerms, isFalse);
    final account = accountWith(status: 'guest', notice: 'terms');
    expect(account.hasTerms, isTrue);

    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return {'mode': 'misn', 'revision': ++revision, 'status': 'guest'};
    });
    await account.acceptNotice();
    expect(calls, [MethodChannelMethods.acceptNotice]);
  });

  test('the initial comes from the email', () {
    String? initialOf(String? email) =>
        accountWith(status: 'signedIn', email: email).initial;
    expect(initialOf('anna@example.com'), 'A');
    expect(initialOf('юля@example.com'), 'Ю');
    expect(initialOf(''), isNull);
    expect(initialOf(null), isNull);
  });
}
