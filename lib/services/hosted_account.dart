import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/hosted_error.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/services/hosted_sign_in.dart';

/// Shared projection of the native session.
///
/// The guest token and the session token stay on the native side. Only the
/// one-time token of a sign-in passes through here, on its way from the browser
/// to [exchange].
class HostedAccount extends ChangeNotifier {
  /// Creates an account with an optional provider sync before switching.
  HostedAccount({this.prepareByok});

  /// Synchronizes direct provider settings before enabling the shortcut.
  final Future<void> Function()? prepareByok;

  static const _channel = MethodChannel(MethodChannelMethods.channelName);
  Map<Object?, Object?> _data = {};
  int _revision = -1;
  bool _confirmed = false;
  bool _changing = false;

  /// Last confirmed selection.
  ProcessingMode get mode =>
      ProcessingMode.values.asNameMap()[_data['mode']] ??
      ProcessingMode.undecided;

  /// Whether native accepted a mode, including no selection.
  bool get configured => _confirmed;

  /// Whether native confirmed the route.
  bool get ready =>
      _confirmed && !_changing && mode != ProcessingMode.undecided;

  /// Whether MISN is selected.
  bool get hosted => mode == ProcessingMode.misn;

  /// Current session and route identity.
  int get generation => _data['generation'] as int? ?? 0;

  /// Whether a local session is available.
  bool get signedIn => _data['status'] == 'signedIn';

  /// Whether rewrites come from the trial of this Mac.
  bool get guest => _data['status'] == 'guest';

  /// Whether the trial is over and nobody is signed in.
  bool get signedOut => _data['status'] == 'signedOut';

  /// Whether Keychain has not told yet who the user is.
  bool get unknown => _data['status'] == 'unknown';

  /// Whether the server has opened a trial for this Mac.
  bool get trialStarted => _data['trialStarted'] == true;

  /// Whether Keychain deletion must be retried.
  bool get deletionPending => _data['status'] == 'deletion';

  /// Account email, when known.
  String? get email => _data['email'] as String?;

  /// The first letter of the email, in place of a picture.
  String? get initial {
    final runes = email?.runes;
    if (runes == null || runes.isEmpty) return null;
    return String.fromCharCode(runes.first).toUpperCase();
  }

  /// Plan name from the server.
  String? get plan => _data['plan'] as String?;

  HostedError? _error;
  HostedError? _signInError;

  /// What has gone wrong last. The next good answer clears it.
  HostedError? get error => _error;

  /// Why the last sign-in has brought no session.
  ///
  /// It stays until the next attempt or another error. The balance is read as
  /// soon as the user comes back from the browser, and its good answer says
  /// nothing about the sign-in.
  HostedError? get signInError => _signInError;

  bool _isExchanging = false;

  void _setError(HostedError? value, {required bool isOfSignIn}) {
    _error = value;
    if (value != null || signedIn) _signInError = isOfSignIn ? value : null;
  }

  /// Base address for sign-in and privacy links.
  Uri get baseURL => Uri.parse(_data['baseURL'] as String? ?? '');

  /// Enables browser actions only after the native environment is known.
  bool get hasEndpoint => baseURL.scheme == 'https' && baseURL.host.isNotEmpty;

  Map<Object?, Object?>? get _quota => _data['quota'] as Map<Object?, Object?>?;

  /// What a guest starts with, until the server opens the trial.
  int? get _startingLimit =>
      guest && !trialStarted ? AppDefaults.hostedGuestLimit : null;

  /// Operations still available.
  int? get remaining => _quota?['remaining'] as int? ?? _startingLimit;

  /// Maximum operations per window.
  int? get limit => _quota?['limit'] as int? ?? _startingLimit;

  /// Whether MISN is selected, but nobody knows what is left.
  bool get _isUnread =>
      hosted && (unknown || (guest || signedIn) && remaining == null);

  /// Whether the balance is being read.
  bool get loading => _isUnread && error == null;

  /// Whether the notice for guests names the terms of use as well.
  bool get hasTerms => _data['notice'] == 'terms';

  /// Next reset in local time, if there is an active window.
  DateTime? get resetAt =>
      DateTime.tryParse(_quota?['resetAt'] as String? ?? '')?.toLocal();

  /// Applies replies and events in native revision order.
  void applySnapshot(Map<Object?, Object?> snapshot) {
    final revision = snapshot['revision']! as int;
    if (revision < _revision) return;
    _revision = revision;
    _data = snapshot;
    _confirmed = snapshot['configured'] != false;
    final error = snapshot['error'] as String?;
    _setError(
      error == null ? null : HostedError.values.byName(error),
      isOfSignIn: _isExchanging,
    );
    notifyListeners();
  }

  /// Reads a stored mode without inferring one from provider keys.
  Future<ProcessingMode?> readMode() async {
    final snapshot = await _channel.invokeMapMethod<Object?, Object?>(
      MethodChannelMethods.getAccount,
    );
    if (snapshot == null || snapshot['stored'] != true) return null;
    applySnapshot(snapshot);
    return mode;
  }

  Future<void> _send(String command, [String? value]) async {
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        command,
        value,
      );
      if (result != null) {
        applySnapshot(result);
        return;
      }
    } on PlatformException {
      // The command may have succeeded despite a lost reply.
    } on MissingPluginException {
      // Retry a read only.
    }
    try {
      final state = await _channel.invokeMapMethod<Object?, Object?>(
        MethodChannelMethods.getAccount,
      );
      if (state != null) {
        applySnapshot(state);
        return;
      }
    } on Exception {
      // Keep the previous snapshot for display but block further runs.
    }
    _confirmed = false;
    _setError(HostedError.unavailable, isOfSignIn: _isExchanging);
    notifyListeners();
  }

  /// Configures the initial route once per launch.
  Future<void> configure(ProcessingMode initial) =>
      _send(MethodChannelMethods.configureMode, initial.name);

  /// Selects a route after the corresponding settings have been synced.
  Future<void> select(ProcessingMode mode) async {
    if (_changing) return;
    if (signingIn) await cancelSignIn();
    _changing = true;
    notifyListeners();
    try {
      if (mode == ProcessingMode.byok) await prepareByok?.call();
      await _send(MethodChannelMethods.selectMode, mode.name);
    } on Exception {
      _setError(HostedError.unavailable, isOfSignIn: false);
    } finally {
      _changing = false;
      notifyListeners();
    }
  }

  /// Selects MISN and starts to read the balance.
  ///
  /// The selection has just asked Keychain. When that has failed, a second
  /// question at once would only repeat the prompt of macOS.
  Future<void> useHosted() async {
    await select(ProcessingMode.misn);
    if (ready && hosted && !unknown && !deletionPending) unawaited(refresh());
  }

  /// Remembers that the user has accepted the notice for guests.
  Future<void> acceptNotice() => _send(MethodChannelMethods.acceptNotice);

  /// Has native exchange a one-time token for a session, which it keeps.
  Future<void> exchange(String ott) async {
    _isExchanging = true;
    try {
      await _send(MethodChannelMethods.exchangeOtt, ott);
    } finally {
      _isExchanging = false;
    }
  }

  /// Ends the sign-in. A late reply does not sign the user in any more.
  Future<void> cancelSignIn() async {
    final flow = _flow;
    _flow = null;
    await flow?.cancel();
    await _send(MethodChannelMethods.cancelSignIn);
  }

  HostedSignIn? _flow;

  /// Whether the user can cancel an open browser handoff.
  bool get signingIn => _flow != null;

  /// Starts an explicit desktop sign-in. At its end the browser shows
  /// [browserText], which sends the user back.
  Future<void> signIn({required String browserText}) async {
    if (!hasEndpoint || signingIn || signedIn || deletionPending) return;
    final flow = _flow = HostedSignIn(
      baseURL: baseURL,
      exchange: exchange,
      browserText: browserText,
    );
    _error = null;
    _signInError = null;
    notifyListeners();
    await flow.start();
    if (_flow != flow) return;
    _flow = null;
    if (flow.error case final code?) _setError(code, isOfSignIn: true);
    notifyListeners();
  }

  /// Updates the active account without submitting a rewrite.
  Future<void> refresh() => _send(MethodChannelMethods.refreshAccount);

  /// Revokes this device's session.
  Future<void> logout() async {
    if (signingIn) await cancelSignIn();
    await _send(MethodChannelMethods.logout);
  }
}
