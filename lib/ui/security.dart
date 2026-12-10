import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import 'util.dart';

/// Your password, two-step verification and signed-in devices.
class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key, required this.model});
  final AppModel model;
  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  Map<String, dynamic>? _sec;
  List<Map<String, dynamic>> _sessions = [];
  String _error = '';
  // Authenticator setup in progress.
  Map<String, dynamic>? _setup;
  final _code = TextEditingController();

  AppModel get m => widget.model;
  Api get api => m.api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await api.getJson('/me/security');
      final l = await api.getJson('/me/sessions');
      if (!mounted) return;
      setState(() {
        _sec = s is Map<String, dynamic> ? s : {};
        _sessions = (l as List).whereType<Map<String, dynamic>>().toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<String?> _askPassword(String why) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm your password'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(why),
            const SizedBox(height: 8),
            TextField(controller: c, obscureText: true, autofocus: true, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()), onSubmitted: (_) => Navigator.pop(ctx, c.text)),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Continue'))],
      ),
    );
    return (r == null || r.isEmpty) ? null : r;
  }

  void _showCodes(List codes) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recovery codes'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Keep these somewhere safe. Each works once if you lose your authenticator. They are not shown again.'),
            const SizedBox(height: 10),
            SelectableText(codes.join('\n'), style: const TextStyle(fontFamily: 'monospace', fontSize: 15, height: 1.6)),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('I saved them'))],
      ),
    );
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _changePassword() async {
    final cur = TextEditingController();
    final next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change password'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: cur, obscureText: true, autofocus: true, decoration: const InputDecoration(labelText: 'Current password')),
            TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Change'))],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await api.sendJson('POST', '/me/password', {'current_password': cur.text, 'new_password': next.text});
      if (mounted) snack(context, 'Password changed. Your other devices were signed out.');
      await _load();
    });
  }

  Future<void> _startSetup() => _run(() async {
        final j = await api.sendJson('POST', '/me/totp/setup');
        if (mounted) setState(() => _setup = j is Map<String, dynamic> ? j : {});
      });

  Future<void> _enable() => _run(() async {
        final j = await api.sendJson('POST', '/me/totp/enable', {'code': _code.text.trim()});
        _code.clear();
        setState(() => _setup = null);
        await _load();
        if (j is Map && j['recovery_codes'] is List) _showCodes(j['recovery_codes'] as List);
      });

  Future<void> _disable() async {
    final pw = await _askPassword('Remove the authenticator app from your account.');
    if (pw == null) return;
    await _run(() async {
      await api.sendJson('DELETE', '/me/totp', {'password': pw});
      await _load();
    });
  }

  Future<void> _newCodes() async {
    final pw = await _askPassword('Creating new recovery codes makes the old ones stop working.');
    if (pw == null) return;
    await _run(() async {
      final j = await api.sendJson('POST', '/me/recovery-codes', {'password': pw});
      await _load();
      if (j is Map && j['recovery_codes'] is List) _showCodes(j['recovery_codes'] as List);
    });
  }

  Widget _qr(String uri) {
    try {
      final i = uri.indexOf(',');
      return Image.memory(base64Decode(uri.substring(i + 1)), width: 180, height: 180, filterQuality: FilterQuality.none);
    } catch (_) {
      return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sec = _sec;
    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: sec == null
          ? Center(child: _error.isEmpty ? const CircularProgressIndicator() : Text(_error))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(padding: const EdgeInsets.all(20), children: [
                  Text('Password', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: _changePassword, icon: const Icon(Icons.password), label: const Text('Change password'))),
                  const Divider(height: 36),
                  Text('Two-step verification', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (sec['required'] == true) const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Your organization requires a second step when you sign in.')),
                  if (sec['totp_enabled'] == true) ...[
                    const ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.verified_user_outlined), title: Text('Authenticator app is on')),
                    Text('${sec['recovery_codes_left'] ?? 0} recovery codes left.'),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      OutlinedButton(onPressed: _newCodes, child: const Text('New recovery codes')),
                      OutlinedButton(onPressed: _disable, child: const Text('Remove authenticator')),
                    ]),
                  ] else if (_setup == null)
                    Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: _startSetup, icon: const Icon(Icons.qr_code_2), label: const Text('Set up an authenticator app')))
                  else ...[
                    const Text('Scan this code with an authenticator app (or type the key), then enter the code it shows.'),
                    const SizedBox(height: 8),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(color: Colors.white, padding: const EdgeInsets.all(6), child: _qr('${_setup!['qr'] ?? ''}')),
                      const SizedBox(width: 16),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Key'),
                        SelectableText('${_setup!['secret'] ?? ''}', style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
                        const SizedBox(height: 10),
                        SizedBox(width: 200, child: TextField(controller: _code, decoration: const InputDecoration(labelText: 'Code', border: OutlineInputBorder(), isDense: true), onSubmitted: (_) => _enable())),
                        const SizedBox(height: 8),
                        Row(children: [FilledButton(onPressed: _enable, child: const Text('Turn on')), const SizedBox(width: 8), TextButton(onPressed: () => setState(() => _setup = null), child: const Text('Cancel'))]),
                      ])),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  Text('Passkeys: ${((sec['passkeys'] as List?) ?? const []).length} registered. Add or remove passkeys in the web interface; the desktop app cannot create them.', style: Theme.of(context).textTheme.bodySmall),
                  const Divider(height: 36),
                  Row(children: [
                    Text('Signed-in devices', style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    TextButton(
                      onPressed: _sessions.length < 2
                          ? null
                          : () => _run(() async {
                                await api.sendJson('POST', '/me/sessions/revoke-others');
                                await _load();
                              }),
                      child: const Text('Sign out all others'),
                    ),
                  ]),
                  for (final s in _sessions)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(s['current'] == true ? Icons.computer : Icons.devices_other),
                      title: Text('${s['user_agent'] ?? ''}'.isEmpty ? 'Unknown device' : '${s['user_agent']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${s['ip'] ?? ''} · last used ${shortDate('${s['last_seen_at'] ?? ''}')}${s['current'] == true ? ' · this device' : ''}${s['sso'] == true ? ' · single sign-on' : ''}'),
                      trailing: s['current'] == true
                          ? null
                          : IconButton(
                              tooltip: 'Sign out this device',
                              icon: const Icon(Icons.logout),
                              onPressed: () => _run(() async {
                                await api.sendJson('DELETE', '/me/sessions/${s['id']}');
                                await _load();
                              }),
                            ),
                    ),
                ]),
              ),
            ),
    );
  }
}
