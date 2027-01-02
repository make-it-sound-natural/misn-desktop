import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:make_it_sound_natural/models/hosted_error.dart';
import 'package:url_launcher/url_launcher.dart';

/// A single desktop authorization attempt over IPv4 loopback.
class HostedSignIn {
  /// [open] substitutes the external browser in loopback tests.
  HostedSignIn({
    required this.baseURL,
    required this.exchange,
    required this.browserText,
    this.open = _open,
    this.timeout = const Duration(minutes: 5),
  });

  /// Fixed service origin supplied by native code.
  final Uri baseURL;

  /// Hand off the one-time token without retaining it.
  final Future<void> Function(String) exchange;

  /// What the browser shows once the user has signed in there.
  final String browserText;

  /// System browser launcher.
  final Future<bool> Function(Uri) open;

  /// Lifetime of the callback listener.
  final Duration timeout;

  static Future<bool> _open(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  HttpServer? _server;
  Timer? _timer;
  Completer<void>? _pending;

  /// Failure to open the browser or reach the listener.
  HostedError? error;

  /// Listens only for this attempt. Duplicate clicks do nothing.
  Future<void> start() async {
    if (_pending != null) return;
    final pending = _pending = Completer<void>();
    error = null;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (_pending != pending) {
        await server.close(force: true);
        return;
      }
      _server = server;
      final random = Random.secure();
      final state = base64Url
          .encode(List.generate(32, (_) => random.nextInt(256)))
          .replaceAll('=', '');
      final port = server.port;
      final startURL = baseURL
          .resolve('/v1/auth/desktop/start')
          .replace(
            queryParameters: {'port': '$port', 'state': state},
          );
      var accepted = false;
      void fail(HostedError reason) {
        if (_pending != pending) return;
        error = reason;
        unawaited(cancel());
      }

      _timer = Timer(timeout, () => fail(HostedError.timeout));
      server.listen((request) async {
        try {
          final query = request.uri.queryParametersAll;
          final values = query['ott'];
          final valid =
              !accepted &&
              _pending == pending &&
              request.method == 'GET' &&
              request.headers.value(HttpHeaders.hostHeader) ==
                  '127.0.0.1:$port' &&
              request.uri.path == '/callback' &&
              query['state']?.length == 1 &&
              query['state']?.single == state &&
              values != null &&
              values.length == 1 &&
              values.single.trim().isNotEmpty;
          if (valid) accepted = true;
          final response = request.response;
          response.headers
            ..set(HttpHeaders.cacheControlHeader, 'no-store')
            ..contentType = ContentType.text;
          await (response
                ..statusCode = valid ? HttpStatus.ok : HttpStatus.badRequest
                ..write(valid ? browserText : 'Invalid callback.'))
              .close();
          if (!valid || _pending != pending) return;
          _timer?.cancel();
          await server.close(force: true);
          if (_pending != pending) return;
          await exchange(values.single);
          if (_pending == pending) await cancel();
        } on Exception {
          if (accepted) fail(HostedError.unavailable);
        }
      }, onError: (Object _) => fail(HostedError.unavailable));
      if (!await open(startURL)) fail(HostedError.unavailable);
      await pending.future;
    } on Exception {
      if (_pending == pending) error = HostedError.unavailable;
    } finally {
      if (_pending == pending) await cancel();
    }
  }

  /// Stops accepting callbacks and releases the port.
  Future<void> cancel() async {
    final pending = _pending;
    _pending = null;
    _timer?.cancel();
    _timer = null;
    final server = _server;
    _server = null;
    await server?.close(force: true);
    pending?.complete();
  }
}
