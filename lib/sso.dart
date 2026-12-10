import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'api.dart';

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

/// Single sign-on: the system browser goes to the identity provider and comes
/// back to a one-shot server on this computer's loopback address, which
/// receives a one-time code. The code is worthless without the secret that
/// only this app holds.
Future<void> signInWithSso(Api api, String email, Future<void> Function(String url) open) async {
  final rnd = Random.secure();
  final verifier = _b64(List.generate(32, (_) => rnd.nextInt(256)));
  final challenge = _b64(sha256.convert(utf8.encode(verifier)).bytes);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  try {
    final port = server.port;
    final url = await api.ssoStart(email, challenge, 'http://127.0.0.1:$port/sso');
    if (url.isEmpty) throw ApiException(0, 'The server did not start a single sign-in.');
    try {
      await open(url);
    } catch (e) {
      throw ApiException(0, 'The browser could not be opened: $e');
    }
    final code = await _waitForCode(server, port);
    await api.ssoFinish(code, verifier);
  } finally {
    await server.close(force: true);
  }
}

Future<String> _waitForCode(HttpServer server, int port) async {
  try {
    await for (final req in server.timeout(const Duration(minutes: 5))) {
      // Only the browser's redirect to /sso, addressed to this port.
      if (req.method != 'GET' || req.uri.path != '/sso' || req.headers.host != '127.0.0.1' || req.headers.port != port) {
        req.response.statusCode = 404;
        await req.response.close();
        continue;
      }
      final code = req.uri.queryParameters['code'] ?? '';
      final error = req.uri.queryParameters['error'] ?? '';
      final ok = code.isNotEmpty && error.isEmpty;
      req.response.headers.contentType = ContentType.html;
      req.response.headers.set('Cache-Control', 'no-store');
      req.response.write('<!doctype html><meta charset="utf-8"><title>MailDaemon</title>'
          '<body style="font-family:sans-serif;margin:3em"><h2>${ok ? 'Signed in' : 'Sign-in failed'}</h2>'
          '<p>${ok ? 'You can close this tab and return to MailDaemon.' : 'Return to MailDaemon and try again.'}</p></body>');
      await req.response.close();
      if (ok) return code;
      throw ApiException(0, 'Single sign-on failed${error.isEmpty ? '' : ' ($error)'}.');
    }
  } on TimeoutException {
    throw ApiException(0, 'Single sign-on took too long. Try again.');
  }
  throw ApiException(0, 'Single sign-on was cancelled.');
}
