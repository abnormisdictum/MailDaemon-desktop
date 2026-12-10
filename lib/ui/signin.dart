import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import 'brand.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.model});
  final AppModel model;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _server = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _allowHttp = false;
  bool _busy = false;
  bool _recovery = false;
  String _error = '';
  String _mfaToken = '';

  AppModel get m => widget.model;

  @override
  void initState() {
    super.initState();
    _server.text = m.store.serverUrl;
    _allowHttp = m.store.allowHttp;
    _error = m.error;
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await f();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = 'Something went wrong: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final needServer = m.phase == Phase.needServer;
    final mfa = _mfaToken.isNotEmpty;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: BrandMark(size: 56)),
                const SizedBox(height: 12),
                Text(needServer ? 'MailDaemon' : m.boot.instanceName,
                    style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text(
                  needServer
                      ? 'Connect to your MailDaemon server. The app talks to this server only.'
                      : mfa
                          ? 'Two-step verification'
                          : 'Sign in to ${m.store.serverUrl}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                if (needServer) ...[
                  TextField(
                    controller: _server,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Server address', hintText: 'mail.example.com', border: OutlineInputBorder()),
                    onSubmitted: (_) => _connect(),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _allowHttp,
                    onChanged: (v) => setState(() => _allowHttp = v ?? false),
                    title: const Text('Allow http:// (a server on my own network without HTTPS)'),
                  ),
                  FilledButton(onPressed: _busy ? null : _connect, child: const Text('Connect')),
                ] else if (!mfa) ...[
                  TextField(
                    controller: _email,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _busy ? null : _login, child: const Text('Sign in')),
                  if (m.boot.sso)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _sso,
                        icon: const Icon(Icons.badge_outlined),
                        label: const Text('Sign in with single sign-on'),
                      ),
                    ),
                  TextButton(onPressed: m.changeServer, child: const Text('Use a different server')),
                ] else ...[
                  TextField(
                    controller: _code,
                    autofocus: true,
                    decoration: InputDecoration(
                        labelText: _recovery ? 'Recovery code' : 'Code from your authenticator app', border: const OutlineInputBorder()),
                    onSubmitted: (_) => _verify(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _busy ? null : _verify, child: const Text('Verify')),
                  TextButton(
                    onPressed: () => setState(() {
                      _recovery = !_recovery;
                      _code.clear();
                    }),
                    child: Text(_recovery ? 'Use an authenticator code' : 'Use a recovery code'),
                  ),
                ],
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error), textAlign: TextAlign.center),
                  ),
                if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _connect() => _run(() => m.chooseServer(_server.text, _allowHttp));

  Future<void> _login() => _run(() async {
        final step = await m.login(_email.text.trim(), _password.text);
        if (step.mfaRequired) {
          setState(() => _mfaToken = step.mfaToken);
        }
      });

  Future<void> _sso() {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Enter your email address first.');
      return Future.value();
    }
    setState(() => _error = 'Finish signing in in your browser…');
    return _run(() => m.ssoLogin(_email.text.trim()));
  }

  Future<void> _verify() => _run(() async {
        final c = _code.text.trim();
        await m.mfa(_mfaToken, code: _recovery ? '' : c, recovery: _recovery ? c : '');
      });
}
