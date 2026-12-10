import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'models.dart';
import 'store.dart';

/// An error the API reported, or a network problem (status 0).
class ApiException implements Exception {
  ApiException(this.status, this.message, {this.code = '', this.field = ''});
  final int status;
  final String message;
  final String code;
  final String field;
  @override
  String toString() => message;
}

const appVersion = '0.1.0';
const _sessionCookie = 'md_session';
const _maxBody = 64 * 1024 * 1024;

/// The MailDaemon API. This is the only code in the app that opens a network
/// connection, and it only ever opens one to the server chosen at sign-in:
/// every URL is checked against that server's scheme, host and port, and
/// redirects are never followed.
class Api {
  Api(this.store, {required this.onSignedOut});
  final Store store;
  final void Function() onSignedOut;
  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  HttpClient? _sse;

  Uri? get base {
    final u = Uri.tryParse(store.serverUrl);
    if (u == null || !u.hasAuthority || u.host.isEmpty) return null;
    if (u.scheme != 'https' && u.scheme != 'http') return null;
    return u;
  }

  /// Turns what the person typed into a server address, or null.
  static String? normalize(String input, {required bool allowHttp}) {
    var t = input.trim();
    if (t.isEmpty) return null;
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.tryParse(t);
    if (u == null || u.host.isEmpty) return null;
    if (u.scheme != 'https' && !(u.scheme == 'http' && allowHttp)) return null;
    var path = u.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return '${u.scheme}://${u.authority}$path';
  }

  Uri _uri(String path) {
    final b = base;
    if (b == null) throw ApiException(0, 'No server is set.');
    var p = b.path;
    while (p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    final u = Uri.parse('${b.scheme}://${b.authority}$p/api/v1$path');
    _check(u);
    return u;
  }

  void _check(Uri u) {
    final b = base;
    if (b == null || u.scheme != b.scheme || u.host != b.host || u.port != b.port) {
      throw ApiException(0, 'Blocked: the app only connects to your MailDaemon server.');
    }
    if (u.scheme != 'https' && !store.allowHttp) {
      throw ApiException(0, 'Blocked: this server does not use HTTPS.');
    }
  }

  void _prepare(HttpClientRequest req, String method, {String accept = 'application/json'}) {
    req.followRedirects = false;
    req.headers.set('Accept', accept);
    req.headers.set('X-MailDaemon-App', 'desktop/$appVersion');
    final s = store.session;
    if (s != null) req.headers.set('Cookie', '$_sessionCookie=$s');
  }

  void _cookies(HttpClientResponse resp) {
    try {
      for (final c in resp.cookies) {
        if (c.name != _sessionCookie) continue;
        final expired = c.value.isEmpty ||
            (c.maxAge != null && c.maxAge! <= 0) ||
            (c.expires != null && c.expires!.isBefore(DateTime.now()));
        store.setSession(expired ? null : c.value);
      }
    } catch (_) {}
  }

  Future<(int, Uint8List)> _do(String method, String path,
      {String? body, Duration timeout = const Duration(seconds: 60), String accept = 'application/json'}) async {
    final uri = _uri(path);
    try {
      final req = await _http.openUrl(method, uri).timeout(timeout);
      _prepare(req, method, accept: accept);
      if (method != 'GET') {
        req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
        final bytes = utf8.encode(body ?? '');
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final resp = await req.close().timeout(timeout);
      _cookies(resp);
      final out = BytesBuilder(copy: false);
      await for (final chunk in resp.timeout(timeout)) {
        out.add(chunk);
        if (out.length > _maxBody) throw ApiException(0, 'The answer was too large.');
      }
      return (resp.statusCode, out.takeBytes());
    } on ApiException {
      rethrow;
    } on HandshakeException {
      throw ApiException(0, 'The server\'s TLS certificate is not trusted.');
    } on TimeoutException {
      throw ApiException(0, 'The server did not answer in time.');
    } on SocketException catch (e) {
      throw ApiException(0, 'Cannot reach the server. Check your connection. (${e.message})');
    } on HttpException catch (e) {
      throw ApiException(0, 'Cannot reach the server. (${e.message})');
    }
  }

  ApiException _problem(int status, Uint8List body) {
    try {
      final j = jsonDecode(utf8.decode(body, allowMalformed: true));
      if (j is Map<String, dynamic>) {
        final detail = (j['detail'] as String?) ?? '';
        final title = (j['title'] as String?) ?? '';
        final e = ApiException(status, detail.isNotEmpty ? detail : (title.isNotEmpty ? title : 'The request failed.'),
            code: (j['code'] as String?) ?? '', field: (j['field'] as String?) ?? '');
        return e;
      }
    } catch (_) {}
    return ApiException(status, 'The request failed (HTTP $status).');
  }

  Future<Uint8List> _bytes(String method, String path, {String? body, Duration? timeout, String accept = 'application/json'}) async {
    final (status, data) = await _do(method, path, body: body, timeout: timeout ?? const Duration(seconds: 60), accept: accept);
    if (status >= 200 && status < 300) return data;
    final e = _problem(status, data);
    if (e.code == 'unauthenticated') {
      await store.setSession(null);
      onSignedOut();
    }
    throw e;
  }

  Future<dynamic> _json(String method, String path, {Object? body, Duration? timeout}) async {
    final data = await _bytes(method, path, body: body == null ? null : jsonEncode(body), timeout: timeout);
    if (data.isEmpty) return <String, dynamic>{};
    return jsonDecode(utf8.decode(data));
  }

  Map<String, dynamic> _obj(dynamic j) => j is Map<String, dynamic> ? j : <String, dynamic>{};
  List<Map<String, dynamic>> _list(dynamic j) => j is List ? j.whereType<Map<String, dynamic>>().toList() : [];

  static String query(Map<String, String> params) => params.entries
      .where((e) => e.value.isNotEmpty)
      .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
      .join('&');

  // ---- signing in ----
  Future<Bootstrap> bootstrap() async => Bootstrap.fromJson(_obj(await _json('GET', '/bootstrap')));
  Future<Me> me() async => Me.fromJson(_obj(await _json('GET', '/me')));
  Future<LoginStep> login(String email, String password) async =>
      LoginStep.fromJson(_obj(await _json('POST', '/auth/login', body: {'email': email, 'password': password})));
  Future<void> mfa(String token, {String code = '', String recovery = ''}) async {
    await _json('POST', '/auth/mfa', body: {'mfa_token': token, if (code.isNotEmpty) 'code': code, if (recovery.isNotEmpty) 'recovery_code': recovery});
  }

  Future<void> logout() async {
    try {
      await _json('POST', '/auth/logout');
    } finally {
      await store.setSession(null);
    }
  }

  Future<String> ssoStart(String email, String challenge, String redirect) async {
    final j = _obj(await _json('POST', '/auth/oidc/start', body: {'email': email, 'app_challenge': challenge, 'app_redirect': redirect}));
    return (j['redirect_url'] as String?) ?? '';
  }

  Future<void> ssoFinish(String code, String verifier) => _json('POST', '/auth/oidc/app', body: {'code': code, 'verifier': verifier});

  Future<List<SessionInfo>> sessions() async => _list(await _json('GET', '/me/sessions')).map(SessionInfo.fromJson).toList();

  // ---- mail ----
  Future<List<MailAccount>> accounts() async => _list(await _json('GET', '/mail/accounts')).map(MailAccount.fromJson).toList();
  Future<List<Mailbox>> mailboxes() async => _list(await _json('GET', '/mail/mailboxes')).map(Mailbox.fromJson).toList();
  Future<List<TagCount>> tags() async => _list(await _json('GET', '/mail/tags')).map(TagCount.fromJson).toList();
  Future<MessagePage> messages(Map<String, String> params) async =>
      MessagePage.fromJson(_obj(await _json('GET', '/mail/messages?${query(params)}')));
  Future<MessageDetail> message(String id) async => MessageDetail.fromJson(_obj(await _json('GET', '/mail/messages/$id')));
  Future<void> syncAccount(String id) => _json('POST', '/mail/accounts/$id/sync');
  Future<void> setSeen(String id, bool seen) => _json('PATCH', '/mail/messages/$id', body: {'seen': seen});
  Future<void> deleteMessage(String id, {required bool fromServer}) =>
      _json('DELETE', '/mail/messages/$id?from=${fromServer ? 'server' : 'maildaemon'}');

  /// One action on some messages: type is seen, unseen, star, unstar,
  /// importance, tag, untag, move or delete.
  Future<BulkResult> bulk(List<String> ids, String type, {Map<String, Object?> extra = const {}}) async =>
      BulkResult.fromJson(_obj(await _json('POST', '/mail/messages/bulk', body: {'type': type, ...extra, 'ids': ids})));

  /// One action on every message matching a filter (the list's filters).
  Future<BulkResult> bulkFilter(Map<String, String> filter, String type, {Map<String, Object?> extra = const {}}) async =>
      BulkResult.fromJson(_obj(await _json('POST', '/mail/messages/bulk', body: {'type': type, ...extra, 'filter': filter})));

  Future<void> renameFolder(String id, String name) => _json('PATCH', '/mail/mailboxes/$id', body: {'name': name});
  Future<void> deleteFolder(String id) => _json('DELETE', '/mail/mailboxes/$id');

  Future<Mailbox> createFolder(String accountId, String parentId, String name) async => Mailbox.fromJson(
      _obj(await _json('POST', '/mail/mailboxes', body: {'account_id': accountId, 'parent_id': parentId, 'name': name})));

  Future<Map<String, dynamic>> sendMail({
    required String accountId,
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
    String inReplyTo = '',
    String references = '',
    List<Map<String, String>> attachments = const [],
  }) async =>
      _obj(await _json('POST', '/mail/send',
          body: {
            'account_id': accountId,
            'to': to,
            'cc': cc,
            'bcc': bcc,
            'subject': subject,
            'body': body,
            'in_reply_to': inReplyTo,
            'references': references,
            'attachments': attachments,
          },
          timeout: const Duration(minutes: 5)));

  /// The server-sanitized HTML of a message.
  Future<String> html(String id, {bool external = false}) async {
    final data = await _bytes('GET', '/mail/messages/$id/html?scroll=1${external ? '&external=1' : ''}', accept: 'text/html');
    return utf8.decode(data, allowMalformed: true);
  }

  /// Fetches a file from the server: an inline image or an attachment. The
  /// path is the part after /api/v1, or a full /api/v1/… path.
  Future<Uint8List> fetch(String path, {int maxBytes = 25 * 1024 * 1024}) async {
    var p = path;
    if (p.startsWith('/api/v1/')) p = p.substring('/api/v1'.length);
    final data = await _bytes('GET', p, accept: '*/*', timeout: const Duration(minutes: 2));
    if (data.length > maxBytes) throw ApiException(0, 'The file is too large to show.');
    return data;
  }

  /// Turns an image address found in a message into a server path, or null
  /// if it does not point at the chosen server.
  String? serverPath(String src) {
    final b = base;
    if (b == null) return null;
    final u = Uri.tryParse(src.trim());
    if (u == null) return null;
    if (!u.hasScheme && !u.hasAuthority && u.path.startsWith('/api/v1/')) {
      return u.hasQuery ? '${u.path}?${u.query}' : u.path;
    }
    if (u.scheme == b.scheme && u.host == b.host && u.port == b.port && u.path.startsWith('/api/v1/')) {
      return u.hasQuery ? '${u.path}?${u.query}' : u.path;
    }
    return null;
  }

  // ---- everything else, as JSON the pages read directly ----
  Future<dynamic> getJson(String path) => _json('GET', path);
  Future<dynamic> sendJson(String method, String path, [Object? body]) =>
      _json(method, path, body: body, timeout: const Duration(minutes: 5));

  /// Posts a request the server answers as JSON lines (the AI), calling
  /// onText with the text so far, and returns the final "done" event.
  Future<Map<String, dynamic>> stream(String path, Map<String, Object?> body,
      {required void Function(String text, bool thinking) onText, void Function(String status)? onStatus}) async {
    final uri = _uri(path);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.openUrl('POST', uri);
      _prepare(req, 'POST', accept: 'application/x-ndjson');
      req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      final bytes = utf8.encode(jsonEncode({...body, 'stream': true}));
      req.contentLength = bytes.length;
      req.add(bytes);
      final resp = await req.close();
      _cookies(resp);
      final ct = resp.headers.contentType?.mimeType ?? '';
      if (resp.statusCode < 200 || resp.statusCode >= 300 || ct != 'application/x-ndjson') {
        final b = await resp.fold<BytesBuilder>(BytesBuilder(), (b, d) => b..add(d));
        throw _problem(resp.statusCode, b.takeBytes());
      }
      final text = StringBuffer();
      await for (final line in resp.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(minutes: 10))) {
        if (line.trim().isEmpty) continue;
        final j = jsonDecode(line);
        if (j is! Map<String, dynamic>) continue;
        switch (j['type']) {
          case 'delta':
            text.write((j['text'] as String?) ?? '');
            onText(text.toString(), false);
          case 'thinking':
            if (text.isEmpty) onText('', true);
          case 'status':
            onStatus?.call((j['text'] as String?) ?? '');
          case 'error':
            throw ApiException(502, ((j['detail'] as String?) ?? '').isNotEmpty ? j['detail'] as String : 'The assistant failed.');
          case 'done':
            return j;
        }
      }
      throw ApiException(0, 'The answer ended unexpectedly. Try again.');
    } on SocketException {
      throw ApiException(0, 'The connection was lost while the answer was being written. Try again.');
    } on TimeoutException {
      throw ApiException(0, 'The assistant did not answer in time.');
    } finally {
      client.close(force: true);
    }
  }

  // ---- live updates ----

  /// The server's event stream. Ends when the connection drops; the caller
  /// reconnects and reloads everything.
  Stream<SseEvent> events() async* {
    final uri = _uri('/events');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    _sse = client;
    try {
      final req = await client.openUrl('GET', uri);
      _prepare(req, 'GET', accept: 'text/event-stream');
      final resp = await req.close();
      _cookies(resp);
      if (resp.statusCode != 200) {
        final body = await resp.fold<BytesBuilder>(BytesBuilder(), (b, d) => b..add(d));
        final e = _problem(resp.statusCode, body.takeBytes());
        if (e.code == 'unauthenticated') {
          await store.setSession(null);
          onSignedOut();
        }
        throw e;
      }
      var name = '';
      final data = StringBuffer();
      // The server pings every 25 s; silence for much longer means the
      // connection is dead.
      final lines = resp.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 75));
      await for (final line in lines) {
        if (line.isEmpty) {
          if (name.isNotEmpty) yield SseEvent(name, data.toString());
          name = '';
          data.clear();
        } else if (line.startsWith('event:')) {
          name = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          data.write(line.substring(5).trim());
        }
      }
    } on SocketException catch (e) {
      throw ApiException(0, 'Live updates disconnected. (${e.message})');
    } on HandshakeException {
      throw ApiException(0, 'The server\'s TLS certificate is not trusted.');
    } finally {
      client.close(force: true);
      if (identical(_sse, client)) _sse = null;
    }
  }

  void stopEvents() {
    _sse?.close(force: true);
    _sse = null;
  }
}
