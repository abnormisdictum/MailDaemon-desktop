import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import 'page.dart';
import 'util.dart';

/// Organization administration: people and the activity log.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: AppPage(
        title: 'Administration',
        below: const Align(
          alignment: Alignment.centerLeft,
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(icon: Icon(Icons.group_outlined), text: 'People'), Tab(icon: Icon(Icons.history), text: 'Activity')],
          ),
        ),
        child: TabBarView(children: [_Users(model: model), _Audit(model: model)]),
      ),
    );
  }
}

class _Users extends StatefulWidget {
  const _Users({required this.model});
  final AppModel model;
  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  List<Map<String, dynamic>>? _users;
  String _error = '';

  Api get api => widget.model.api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final j = await api.getJson('/admin/users');
      if (mounted) setState(() => _users = (j as List).whereType<Map<String, dynamic>>().toList());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<void> Function() f, {String? done}) async {
    try {
      await f();
      if (done != null && mounted) snack(context, done);
      await _load();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _edit(Map<String, dynamic>? u) async {
    final email = TextEditingController(text: '${u?['email'] ?? ''}');
    final name = TextEditingController(text: '${u?['name'] ?? ''}');
    final pass = TextEditingController();
    var role = '${u?['role'] ?? 'user'}';
    var disabled = u?['disabled'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(u == null ? 'New person' : 'Edit ${u['email']}'),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (u == null) TextField(controller: email, decoration: const InputDecoration(labelText: 'Email')),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: role == 'tenant_admin' ? role : 'user',
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [DropdownMenuItem(value: 'user', child: Text('Member')), DropdownMenuItem(value: 'tenant_admin', child: Text('Administrator'))],
                onChanged: (v) => set(() => role = v ?? 'user'),
              ),
              if (u == null) TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'First password', helperText: 'They must change it when they sign in.')),
              if (u != null) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Account disabled'), value: disabled, onChanged: (v) => set(() => disabled = v)),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
        ),
      ),
    );
    if (ok != true) return;
    await _run(() async {
      if (u == null) {
        await api.sendJson('POST', '/admin/users', {'email': email.text.trim(), 'name': name.text.trim(), 'role': role, 'password': pass.text});
      } else {
        await api.sendJson('PATCH', '/admin/users/${u['id']}', {'name': name.text.trim(), 'role': role, 'disabled': disabled});
      }
    });
  }

  Future<void> _resetPassword(Map<String, dynamic> u) async {
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New password for ${u['email']}'),
        content: SizedBox(width: 380, child: TextField(controller: pass, obscureText: true, autofocus: true, decoration: const InputDecoration(labelText: 'Password', helperText: 'They must change it at the next sign-in.'))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Set'))],
      ),
    );
    if (ok != true) return;
    await _run(() => api.sendJson('POST', '/admin/users/${u['id']}/password', {'password': pass.text}), done: 'Password set.');
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return users == null
        ? Center(child: _error.isEmpty ? const CircularProgressIndicator() : Text(_error))
        : ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => _edit(null), icon: const Icon(Icons.person_add_alt, size: 18), label: const Text('Add person'))),
              ),
              for (final u in users)
                ListTile(
                  leading: Icon(u['role'] == 'tenant_admin' ? Icons.admin_panel_settings_outlined : Icons.person_outline),
                  title: Text('${u['name']}'.isEmpty ? '${u['email']}' : '${u['name']}  ·  ${u['email']}'),
                  subtitle: Text([
                    u['role'] == 'tenant_admin' ? 'Administrator' : 'Member',
                    if (u['disabled'] == true) 'disabled',
                    if (u['totp_enabled'] == true || (u['passkeys'] ?? 0) != 0) 'two-step on',
                    if (u['platform_member'] == true) 'platform administrator',
                  ].join(' · ')),
                  trailing: u['platform_member'] == true
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (v) async {
                            switch (v) {
                              case 'edit':
                                _edit(u);
                              case 'password':
                                _resetPassword(u);
                              case 'mfa':
                                if (await confirm(context, 'Reset two-step verification?', '${u['email']} will have to set it up again.', yes: 'Reset')) {
                                  _run(() => api.sendJson('POST', '/admin/users/${u['id']}/mfa-reset'), done: 'Two-step verification reset.');
                                }
                              case 'delete':
                                if (await confirm(context, 'Delete ${u['email']}?', 'Their account and mail in MailDaemon are deleted. This cannot be undone.', yes: 'Delete')) {
                                  _run(() => api.sendJson('DELETE', '/admin/users/${u['id']}'));
                                }
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.edit_outlined), title: Text('Edit…'))),
                            PopupMenuItem(value: 'password', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.key_outlined), title: Text('Set a new password…'))),
                            PopupMenuItem(value: 'mfa', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.phonelink_lock_outlined), title: Text('Reset two-step verification…'))),
                            PopupMenuItem(value: 'delete', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.delete_outline), title: Text('Delete…'))),
                          ],
                        ),
                ),
            ]);
  }
}

class _Audit extends StatefulWidget {
  const _Audit({required this.model});
  final AppModel model;
  @override
  State<_Audit> createState() => _AuditState();
}

class _AuditState extends State<_Audit> {
  final List<Map<String, dynamic>> _rows = [];
  bool _more = true;
  bool _loading = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final before = _rows.isEmpty ? '' : '?before=${_rows.last['id']}';
      final j = await widget.model.api.getJson('/admin/audit$before');
      final list = (j is List ? j : (j is Map ? (j['entries'] ?? j['audit'] ?? const []) : const [])) as List;
      final got = list.whereType<Map<String, dynamic>>().toList();
      if (mounted) {
        setState(() {
          _rows.addAll(got);
          _more = got.length >= 50;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_error.isNotEmpty) return Center(child: Text(_error));
    if (_rows.isEmpty && _loading) return const Center(child: CircularProgressIndicator());
    return ListView(children: [
      for (final r in _rows)
        ListTile(
          dense: true,
          title: Text('${r['action']}  ·  ${r['actor_email'] ?? ''}'),
          subtitle: Text('${r['detail'] ?? ''}'),
          trailing: Text('${longDate('${r['at'] ?? ''}')}\n${r['ip'] ?? ''}', textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall),
        ),
      if (_more) Padding(padding: const EdgeInsets.all(12), child: Center(child: TextButton(onPressed: _loading ? null : _load, child: Text(_loading ? 'Loading…' : 'Show more')))),
    ]);
  }
}
