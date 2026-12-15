import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../model.dart';
import '../models.dart';
import 'util.dart';

/// Adds or edits a mail account (a = null adds one), like the web interface.
Future<void> showAccountDialog(BuildContext context, AppModel model, MailAccount? a) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 780),
        child: _AccountForm(model: model, account: a),
      ),
    ),
  );
}

const _ports = {
  'imap': {'tls': 993, 'starttls': 143, 'none': 143},
  'pop3': {'tls': 995, 'starttls': 110, 'none': 110},
  'smtp': {'tls': 465, 'starttls': 587, 'none': 25},
};
const _security = {'tls': 'SSL/TLS (recommended)', 'starttls': 'STARTTLS', 'none': 'None (no encryption)'};

class _AccountForm extends StatefulWidget {
  const _AccountForm({required this.model, this.account});
  final AppModel model;
  final MailAccount? account;
  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  AppModel get m => widget.model;
  MailAccount? get a => widget.account;
  Map<String, dynamic> get r => a?.raw ?? const {};
  bool get isNew => a == null;

  late final _name = TextEditingController(text: '${r['name'] ?? ''}');
  late final _email = TextEditingController(text: '${r['email'] ?? ''}');
  late final _sender = TextEditingController(text: '${r['sender_name'] ?? ''}');
  late final _inHost = TextEditingController(text: '${r['in_host'] ?? ''}');
  late final _inPort = TextEditingController(text: '${r['in_port'] ?? 993}');
  late final _inUser = TextEditingController(text: '${r['in_username'] ?? ''}');
  final _inPass = TextEditingController();
  late final _smtpHost = TextEditingController(text: '${r['smtp_host'] ?? ''}');
  late final _smtpPort = TextEditingController(text: '${r['smtp_port'] ?? 465}');
  late final _smtpUser = TextEditingController(text: '${r['smtp_username'] ?? ''}');
  final _smtpPass = TextEditingController();
  late final _interval = TextEditingController(text: '${r['sync_interval_minutes'] ?? 5}');
  late String _protocol = '${r['in_protocol'] ?? 'imap'}';
  late String _inSec = '${r['in_security'] ?? 'tls'}';
  late String _smtpSec = '${r['smtp_security'] ?? 'tls'}';
  late String _auth = '${r['auth_method'] ?? 'password'}';
  late String _idle = '${r['idle_mode'] ?? 'inbox'}';
  late bool _same = isNew || r['smtp_username'] == r['in_username'];
  late bool _saveSent = r['save_sent_to_server'] == true;
  late bool _syncOn = isNew ? true : r['sync_enabled'] != false;

  bool _msAllowed = false;
  String _flowId = '';
  String _msText = '';
  String _msCode = '';
  String _msUri = '';
  bool _busy = false;
  bool _testing = false;
  String _error = '';
  List<(String, bool)> _results = [];
  bool _gone = false;

  bool get _isMs => _auth == 'oauth_microsoft';

  @override
  void initState() {
    super.initState();
    m.api.getJson('/mail/providers').then((j) {
      if (mounted) setState(() => _msAllowed = j is Map && j['microsoft'] == true);
    }).catchError((_) {});
    if (isNew) {
      _email.addListener(_guess);
    }
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  /// Fills in obvious server names from the address, like the web form.
  void _guess() {
    final email = _email.text.trim();
    final domain = email.contains('@') ? email.split('@').last : '';
    if (_inUser.text.isEmpty && email.contains('@')) _inUser.text = email;
    if (domain.isNotEmpty) {
      if (_inHost.text.isEmpty) _inHost.text = '$_protocol.$domain';
      if (_smtpHost.text.isEmpty) _smtpHost.text = 'smtp.$domain';
      if (_name.text.isEmpty) _name.text = domain;
    }
  }

  Map<String, dynamic> _payload() => {
        'name': _name.text,
        'email': _email.text,
        'sender_name': _sender.text,
        'in_protocol': _protocol,
        'in_host': _inHost.text,
        'in_port': int.tryParse(_inPort.text) ?? 0,
        'in_security': _inSec,
        'in_username': _inUser.text,
        'in_password': _inPass.text.isEmpty ? null : _inPass.text,
        'smtp_host': _smtpHost.text,
        'smtp_port': int.tryParse(_smtpPort.text) ?? 0,
        'smtp_security': _smtpSec,
        'smtp_username': _same ? _inUser.text : _smtpUser.text,
        'smtp_password': _same ? (_inPass.text.isEmpty ? null : _inPass.text) : (_smtpPass.text.isEmpty ? null : _smtpPass.text),
        'sync_interval_minutes': int.tryParse(_interval.text) ?? 0,
        'sync_enabled': _syncOn,
        'auth_method': _auth,
        'oauth_flow_id': _flowId,
        'save_sent_to_server': _protocol == 'imap' && _saveSent,
        'idle_mode': _idle,
        if (a != null) 'account_id': a!.id,
      };

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _error = '';
      _results = [];
    });
    try {
      final j = await m.api.sendJson('POST', '/mail/accounts/test', _payload());
      if (j is Map) {
        final u = '${j['username'] ?? ''}';
        if (u.isNotEmpty && u != _inUser.text) _inUser.text = u;
        (String, bool) line(String label, dynamic c) => ('$label: ${c is Map ? c['detail'] ?? '' : ''}', c is Map && c['ok'] == true);
        if (mounted) setState(() => _results = [line('Incoming', j['incoming']), line('Outgoing', j['smtp'])]);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final body = _payload();
      if (isNew) {
        await m.api.sendJson('POST', '/mail/accounts', body);
      } else {
        await m.api.sendJson('PUT', '/mail/accounts/${a!.id}', body);
      }
      if (!mounted) return;
      Navigator.pop(context);
      await m.refreshAll();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _remove() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Remove ${a!.label}?'),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Removes the account and every message downloaded from it from MailDaemon. Nothing is deleted on the mail server.'),
              const SizedBox(height: 12),
              TextField(controller: c, onChanged: (_) => set(() {}), decoration: InputDecoration(labelText: 'Type "${a!.name}" to confirm', border: const OutlineInputBorder(), isDense: true)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
              onPressed: c.text == a!.name ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Remove account'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await m.api.sendJson('DELETE', '/mail/accounts/${a!.id}');
      if (!mounted) return;
      Navigator.pop(context);
      m.pickFolder();
      await m.refreshAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _changes(String action) async {
    try {
      await m.api.sendJson('POST', '/mail/accounts/${a!.id}/changes?action=$action');
      if (!mounted) return;
      Navigator.pop(context);
      await m.refreshAll();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _startMicrosoft() async {
    setState(() {
      _msText = 'Contacting Microsoft…';
      _msCode = '';
    });
    try {
      final r = await m.api.sendJson('POST', '/mail/oauth/microsoft/start');
      if (r is! Map) return;
      final flow = '${r['flow_id']}';
      final interval = ((r['interval'] as num?) ?? 5).toInt().clamp(2, 60);
      setState(() {
        _msCode = '${r['user_code']}';
        _msUri = '${r['verification_uri']}';
        _msText = 'Open the address, enter this code, sign in and accept. This window updates by itself. The code is valid for ${(((r['expires_in'] as num?) ?? 900) / 60).round()} minutes.';
      });
      while (!_gone) {
        await Future<void>.delayed(Duration(seconds: interval));
        if (_gone) return;
        final p = await m.api.sendJson('POST', '/mail/oauth/microsoft/poll', {'flow_id': flow});
        final status = p is Map ? '${p['status']}' : '';
        if (status == 'pending') continue;
        if (!mounted) return;
        if (status == 'done') {
          final email = '${(p as Map)['email'] ?? ''}';
          setState(() {
            _flowId = flow;
            _msCode = '';
            _msText = 'Signed in as ${email.isEmpty ? 'your Microsoft account' : email}. Save to finish.';
            if (email.isNotEmpty) {
              if (_email.text.isEmpty) _email.text = email;
              _inUser.text = email;
              if (_name.text.isEmpty) _name.text = email.split('@').last;
            }
          });
        } else {
          setState(() {
            _msCode = '';
            _msText = '${(p as Map)['detail'] ?? 'The sign-in did not finish.'}';
          });
        }
        return;
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _msText = e.message);
    }
  }

  void _setAuth(String v) {
    setState(() {
      _auth = v;
      if (_isMs) {
        _inHost.text = 'outlook.office365.com';
        _inSec = 'tls';
        _inPort.text = _protocol == 'pop3' ? '995' : '993';
        _smtpHost.text = 'smtp.office365.com';
        _smtpSec = 'starttls';
        _smtpPort.text = '587';
      }
    });
  }

  Widget _field(String label, TextEditingController c, {bool obscure = false, bool number = false, String? help, String? hint, bool enabled = true}) => TextField(
        controller: c,
        obscureText: obscure,
        enabled: enabled,
        keyboardType: number ? TextInputType.number : null,
        inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 3, hintText: hint, border: const OutlineInputBorder(), isDense: true),
      );

  Widget _drop<T>(String label, T value, Map<T, String> options, ValueChanged<T> onChanged, {String? help, bool enabled = true}) => DropdownButtonFormField<T>(
        key: ValueKey(value),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 4, border: const OutlineInputBorder(), isDense: true),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
      );

  Widget _row(List<Widget> kids) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < kids.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: kids[i])],
        ]),
      );

  Widget _gap(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w);

  /// The incoming-mail part of the form.
  List<Widget> _incoming(ThemeData theme, bool signedIn) => [
          Text('Incoming mail', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _row([
            _drop<String>('Protocol', _protocol, const {'imap': 'IMAP (recommended)', 'pop3': 'POP3'}, (v) {
              setState(() {
                _protocol = v;
                if (v != 'imap') _saveSent = false;
                _inPort.text = '${_ports[v]![_inSec]}';
              });
            }),
            _drop<String>('Security', _inSec, _security, (v) => setState(() {
                  _inSec = v;
                  _inPort.text = '${_ports[_protocol]![v]}';
                })),
          ]),
          _row([_field('Server', _inHost, hint: 'imap.example.com'), _field('Port', _inPort, number: true)]),
          if (_isMs)
            _gap(Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_msText.isNotEmpty
                      ? _msText
                      : signedIn
                          ? 'Signed in with Microsoft as ${_inUser.text}. Sign in again only if syncing reports that the sign-in expired.'
                          : 'Sign in with your Microsoft account to give MailDaemon access to this mailbox. Your Microsoft password is never seen by MailDaemon.'),
                  if (_msCode.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      SelectableText(_msCode, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: 2)),
                      const SizedBox(width: 8),
                      TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: _msCode)), child: const Text('Copy')),
                      TextButton(
                        onPressed: () => openExternal(_msUri).catchError((_) {
                          if (mounted) snack(context, 'Open $_msUri in your browser.');
                        }),
                        child: const Text('Open the sign-in page'),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 8),
                  signedIn ? OutlinedButton(onPressed: _startMicrosoft, child: const Text('Sign in again')) : FilledButton(onPressed: _startMicrosoft, child: const Text('Sign in with Microsoft')),
                ]),
              ),
            ))
          else ...[
            _row([_field('Username', _inUser), _field('Password', _inPass, obscure: true, hint: isNew ? null : 'Stored', help: isNew ? 'Some providers, such as Gmail, require an app password.' : 'Stored encrypted. Leave empty to keep it.')]),
          ],
      ];

  /// The outgoing-mail (SMTP) part of the form.
  List<Widget> _outgoing(ThemeData theme) {
    final imap = _protocol == 'imap';
    return [
          Text('Outgoing mail (SMTP)', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _row([
            _field('Server', _smtpHost, hint: 'smtp.example.com'),
            _drop<String>('Security', _smtpSec, _security, (v) => setState(() {
                  _smtpSec = v;
                  _smtpPort.text = '${_ports['smtp']![v]}';
                })),
            _field('Port', _smtpPort, number: true),
          ]),
          if (!_isMs) ...[
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _same,
              title: const Text('Use the same username and password as for incoming mail'),
              onChanged: (v) => setState(() => _same = v ?? true),
            ),
            if (!_same) _row([_field('SMTP username', _smtpUser), _field('SMTP password', _smtpPass, obscure: true, hint: isNew ? null : 'Stored')]),
          ],
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _saveSent,
            title: const Text("Save a copy of sent messages in the server's Sent folder"),
            subtitle: const Text('IMAP only. Gmail and Microsoft 365 usually save sent mail themselves; turn this on only if yours do not appear there.'),
            onChanged: imap ? (v) => setState(() => _saveSent = v ?? false) : null,
          ),
    ];
  }

  /// The sync schedule and instant delivery part of the form.
  List<Widget> _sync(ThemeData theme) {
    final imap = _protocol == 'imap';
    return [
          const SizedBox(height: 8),
          Text('Sync', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _row([
            _field('Check for new mail every (minutes)', _interval, number: true),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: _syncOn, title: const Text('Check automatically'), onChanged: (v) => setState(() => _syncOn = v ?? true)),
            ),
          ]),
          _gap(_drop<String>('Instant delivery (IMAP IDLE)', _idle, const {
            'inbox': 'Watch the inbox: new mail arrives at once',
            'all': 'Watch every folder (one connection each, at most 10)',
            'off': 'Off: only check on the schedule above',
          }, (v) => setState(() => _idle = v),
              enabled: imap,
              help: '${r['idle_status'] ?? ''} IMAP only. The mail server tells MailDaemon the moment something arrives. Watching every folder needs one open connection per folder.'.trim())),
    ];
  }

  /// Changes waiting to be applied on the server, with retry and discard.
  Widget _pending(ColorScheme scheme) => Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${a!.pending} change(s) are waiting to be applied on the server.${a!.pendingError.isNotEmpty ? ' Last error: ${a!.pendingError}' : ''}'),
                const SizedBox(height: 8),
                Row(children: [
                  OutlinedButton(onPressed: () => _changes('retry'), child: const Text('Retry now')),
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: () => _changes('discard'), child: const Text('Discard them')),
                ]),
              ]),
            );

  /// Remove, cancel, test and save.
  Widget _buttons(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Row(children: [
          if (!isNew) TextButton(onPressed: _busy ? null : _remove, style: TextButton.styleFrom(foregroundColor: scheme.error), child: const Text('Remove account')),
          const Spacer(),
          TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          const SizedBox(width: 4),
          OutlinedButton(onPressed: _busy || _testing ? null : _test, child: Text(_testing ? 'Testing…' : 'Test connection')),
          const SizedBox(width: 8),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : (isNew ? 'Add account' : 'Save changes'))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final signedIn = _flowId.isNotEmpty || (a?.oauth ?? false);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        child: Align(alignment: Alignment.centerLeft, child: Text(isNew ? 'Add mail account' : 'Edit ${a!.label}', style: theme.textTheme.titleLarge)),
      ),
      Flexible(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 8), shrinkWrap: true, children: [
          if (_msAllowed || _isMs)
            _gap(_drop<String>('Sign-in method', _auth, {'password': 'Password', 'oauth_microsoft': 'Microsoft 365 / Outlook.com sign-in'}, _setAuth,
                help: 'Microsoft accounts no longer allow passwords for mail programs; sign in with Microsoft instead.')),
          _row([_field('Account name', _name), _field('Email address', _email)]),
          _gap(_field('Your name', _sender, help: 'Shown to the people you write to.')),
          ..._incoming(theme, signedIn),
          ..._outgoing(theme),
          ..._sync(theme),
          Text('Downloading never changes anything on the server. Marking as read or unread, moving, and deleting with "and the server" are applied there.', style: theme.textTheme.bodySmall),
          if ((a?.pending ?? 0) > 0) _pending(scheme),
          for (final (text, ok) in _results) Padding(padding: const EdgeInsets.only(top: 8), child: Text(text, style: TextStyle(color: ok ? Colors.green.shade600 : scheme.error))),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error, style: TextStyle(color: scheme.error))),
        ]),
      ),
      _buttons(scheme),
    ]);
  }
}
