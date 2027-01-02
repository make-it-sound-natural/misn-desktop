import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/services/hosted_sign_in.dart';

void main() {
  final base = Uri.https('misn.invalid');

  /// The whole answer of the listener, with its headers.
  Future<String> answerTo(
    Uri url, {
    String method = 'GET',
    String? host,
  }) async {
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, url.port);
    try {
      socket.write(
        '$method ${url.path}?${url.query} HTTP/1.1\r\n'
        'Host: ${host ?? url.authority}\r\nConnection: close\r\n\r\n',
      );
      await socket.flush();
      return await utf8.decoder.bind(socket).join();
    } finally {
      socket.destroy();
    }
  }

  Future<int> request(Uri url, {String method = 'GET', String? host}) async {
    final answer = await answerTo(url, method: method, host: host);
    return int.parse(answer.split(' ')[1]);
  }

  test('accepts one valid callback after rejected requests', () async {
    final launched = Completer<Uri>();
    final codes = <String>[];
    final flow = HostedSignIn(
      baseURL: base,
      open: (url) async {
        launched.complete(url);
        return true;
      },
      exchange: (code) async {
        codes.add(code);
      },
      browserText: 'Done',
    );
    final done = flow.start();
    addTearDown(flow.cancel);
    final url = await launched.future;
    expect(url.path, '/v1/auth/desktop/start');
    expect(url.host, base.host);
    expect(url.queryParameters.keys, unorderedEquals(['port', 'state']));
    final state = url.queryParameters['state']!;
    expect(state, matches(RegExp(r'^[a-zA-Z0-9_-]{43}$')));
    final port = int.parse(url.queryParameters['port']!);
    final callback = Uri.parse(
      'http://127.0.0.1:$port/callback?state=$state&ott=only',
    );
    expect(await request(callback, method: 'POST'), isNot(200));
    expect(await request(callback, host: 'localhost:$port'), isNot(200));
    expect(await request(callback, host: '127.0.0.1:1'), isNot(200));
    expect(await request(callback.replace(path: '/other')), isNot(200));
    for (final query in [
      'state=other&ott=a',
      'state=$state&ott=',
      'state=$state',
      'state=$state&state=$state&ott=a',
      'state=$state&ott=a&ott=b',
    ]) {
      expect(await request(callback.replace(query: query)), isNot(200));
    }
    expect(codes, isEmpty);
    expect(await request(callback), 200);
    await done;
    expect(codes, ['only']);
    await expectLater(request(callback), throwsA(isA<SocketException>()));
  });

  test('the browser shows the given words', () async {
    final launched = Completer<Uri>();
    final flow = HostedSignIn(
      baseURL: base,
      open: (url) async {
        launched.complete(url);
        return true;
      },
      exchange: (_) async {},
      browserText: 'Вернитесь в приложение.',
    );
    final done = flow.start();
    addTearDown(flow.cancel);
    final values = (await launched.future).queryParameters;

    final answer = await answerTo(
      Uri.parse(
        'http://127.0.0.1:${values['port']}/callback'
        '?state=${values['state']}&ott=only',
      ),
    );

    expect(answer, contains('content-type: text/plain; charset=utf-8'));
    expect(answer, contains('Вернитесь в приложение.'));
    await done;
  });

  test('closes listener on every exit', () async {
    for (final action in ['cancel', 'timeout', 'failed', 'exchange']) {
      final launched = Completer<Uri>();
      final exchanging = Completer<void>();
      final answer = Completer<void>();
      final flow = HostedSignIn(
        baseURL: base,
        open: (url) async {
          launched.complete(url);
          return action != 'failed';
        },
        timeout: action == 'timeout'
            ? const Duration(milliseconds: 30)
            : const Duration(minutes: 5),
        exchange: (code) {
          if (action != 'exchange') fail('Late exchange');
          exchanging.complete();
          return answer.future;
        },
        browserText: 'Done',
      );
      final done = flow.start();
      final url = await launched.future;
      final port = int.parse(url.queryParameters['port']!);
      if (action == 'cancel') {
        await flow.start();
        await flow.cancel();
      }
      if (action == 'exchange') {
        final state = url.queryParameters['state'];
        final callback = Uri.parse(
          'http://127.0.0.1:$port/callback?state=$state&ott=only',
        );
        expect(await request(callback), 200);
        // The server has not answered yet.
        await exchanging.future;
      } else {
        await done;
      }
      final listener = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
      );
      await listener.close();
      if (action == 'exchange') {
        answer.complete();
        await done;
      }
    }
  });
}
