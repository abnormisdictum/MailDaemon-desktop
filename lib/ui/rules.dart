import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import '../spam.dart';
import 'page.dart';
import 'spam.dart';
import 'util.dart';

const _textOps = {
  'contains': 'contains',
  'not_contains': 'does not contain',
  'is': 'is',
  'is_not': 'is not',
  'starts_with': 'starts with',
  'ends_with': 'ends with',
};

const _fields = {
  'from': 'From',
  'to': 'To or Cc',
  'subject': 'Subject',
  'body': 'Body',
  'any': 'Anything',
  'tag': 'Tag',
  'has_attachment': 'Has attachment',
  'starred': 'Starred',
  'importance': 'Importance',
  'folder': 'Folder',
  'size_kb': 'Size (KB)',
};

Map<String, String> _opsFor(String field) => switch (field) {
      'tag' || 'folder' => {'is': 'is', 'is_not': 'is not'},
      'has_attachment' || 'starred' || 'importance' => {'is': 'is'},
      'size_kb' => {'greater': 'is more than', 'less': 'is less than'},
      _ => _textOps,
    };

const _actionTypes = {
  'seen': 'Mark as read',
  'unseen': 'Mark as unread',
  'star': 'Star',
  'unstar': 'Remove star',
  'importance': 'Set importance',
  'tag': 'Add tags',
  'untag': 'Remove tags',
  'move': 'Move to folder',
  'delete': 'Delete',
};

/// Mail rules: what happens to mail as it arrives.
class RulesPage extends StatefulWidget {
  const RulesPage({super.key, required this.model, this.seed});
  final AppModel model;
  final Map<String, dynamic>? seed; // a rule to start from (not saved yet)
  @override
  State<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<RulesPage> {
  List<Map<String, dynamic>>? _rules;
  String _error = '';

  AppModel get m => widget.model;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.seed != null) WidgetsBinding.instance.addPostFrameCallback((_) => _edit(widget.seed));
  }

  /// Exchanges the places of two rules.
  Future<void> _swap(Map<String, dynamic> a, Map<String, dynamic> b) async {
    final list = _rules;
    if (list == null) return;
    final ids = [for (final r in list) '${(identical(r, a) ? b : identical(r, b) ? a : r)['id']}'];
    try {
      await m.api.sendJson('POST', '/mail/rules/order', {'ids': ids});
      await _load();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _load() async {
    try {
      final j = await m.api.getJson('/mail/rules');
      if (mounted) setState(() => _rules = (j as List).whereType<Map<String, dynamic>>().toList());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Map<String, dynamic> _body(Map<String, dynamic> r, {bool? enabled}) => {
        'name': r['name'],
        'account_id': r['account_id'] ?? '',
        'enabled': enabled ?? r['enabled'] ?? true,
        'match_all': r['match_all'] ?? true,
        'conditions': r['conditions'] ?? [],
        'actions': r['actions'] ?? [],
        'stop': r['stop'] ?? false,
      };

  Future<void> _toggle(Map<String, dynamic> r, bool v) async {
    try {
      await m.api.sendJson('PUT', '/mail/rules/${r['id']}', _body(r, enabled: v));
      await _load();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _run(Map<String, dynamic> r) async {
    if (!await confirm(context, 'Run "${r['name']}" now?', 'It is applied to the mail you already have, not only to new mail.', yes: 'Run')) return;
    try {
      final j = await m.api.sendJson('POST', '/mail/rules/${r['id']}/run');
      if (mounted) snack(context, 'Matched ${j['matched'] ?? 0}, changed ${j['changed'] ?? 0} messages.');
      m.refreshAll();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    if (!await confirm(context, 'Delete "${r['name']}"?', 'Mail already sorted stays where it is.', yes: 'Delete')) return;
    try {
      await m.api.sendJson('DELETE', '/mail/rules/${r['id']}');
      await _load();
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _edit(Map<String, dynamic>? r) async {
    final saved = await showDialog<bool>(context: context, builder: (c) => Dialog(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720), child: _RuleEditor(model: m, rule: r))));
    if (saved == true) await _load();
  }

  Widget _tile(List<Map<String, dynamic>> group, int i) {
    final r = group[i];
    return ListTile(
      leading: Switch(value: r['enabled'] == true, onChanged: (v) => _toggle(r, v)),
      title: Row(children: [
        Flexible(child: Text('${r['name']}', overflow: TextOverflow.ellipsis)),
        if (r['created_by'] == 'ai') const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.auto_awesome, size: 14)),
      ]),
      subtitle: Text('${r['description'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: 'Move up', icon: const Icon(Icons.arrow_upward, size: 18), onPressed: i == 0 ? null : () => _swap(r, group[i - 1])),
        IconButton(tooltip: 'Move down', icon: const Icon(Icons.arrow_downward, size: 18), onPressed: i == group.length - 1 ? null : () => _swap(r, group[i + 1])),
        IconButton(tooltip: 'Run on existing mail', icon: const Icon(Icons.play_arrow), onPressed: () => _run(r)),
        IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(r)),
        IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(r)),
      ]),
    );
  }

  /// One kind of rules under its heading, with a button to add one.
  List<Widget> _section(IconData icon, String title, String help, List<Map<String, dynamic>> group, String empty, VoidCallback onNew, {Widget? settings}) {
    final text = Theme.of(context).textTheme;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Row(children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: text.titleMedium)),
          FilledButton.tonalIcon(onPressed: onNew, icon: const Icon(Icons.add, size: 18), label: const Text('New rule')),
        ]),
      ),
      if (settings != null) settings,
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Text(help, style: text.bodySmall)),
      if (group.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(empty)),
      for (var i = 0; i < group.length; i++) _tile(group, i),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rules = _rules;
    return AppPage(
      title: 'Rules',
      child: rules == null
          ? Center(child: _error.isEmpty ? const CircularProgressIndicator() : Text(_error))
          : ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              ..._section(Icons.bolt_outlined, 'Mail rules', 'They run in order on new mail as it arrives. Old mail is changed only when you run a rule on it.',
                  rules.where((r) => !isSpamRule(r)).toList(), 'No rules yet. Rules sort mail as it arrives: tag, move, star, mark as read.', () => _edit(null)),
              const Divider(height: 32),
              ..._section(Icons.report_gmailerrorred_outlined, 'Spam', 'Your spam rules come before the filter: the first that matches decides.',
                  rules.where(isSpamRule).toList(), 'No spam rules yet. A spam rule says which mail is always spam, or never.', () => _edit({'actions': [<String, dynamic>{'type': 'spam'}]}),
                  settings: SpamSettings(model: m)),
            ]),
    );
  }
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({required this.model, this.rule});
  final AppModel model;
  final Map<String, dynamic>? rule;
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late final TextEditingController _name = TextEditingController(text: '${widget.rule?['name'] ?? ''}');
  late String _account = '${widget.rule?['account_id'] ?? ''}';
  late bool _matchAll = widget.rule?['match_all'] ?? true;
  late bool _stop = widget.rule?['stop'] ?? false;
  late bool _enabled = widget.rule?['enabled'] ?? true;
  late List<Map<String, dynamic>> _conds = [
    for (final c in ((widget.rule?['conditions'] as List?) ?? const []).whereType<Map<String, dynamic>>()) Map<String, dynamic>.from(c)
  ];
  late List<Map<String, dynamic>> _acts = [
    for (final c in ((widget.rule?['actions'] as List?) ?? const []).whereType<Map<String, dynamic>>()) Map<String, dynamic>.from(c)
  ];
  String _error = '';
  String _preview = '';
  bool _busy = false;
  final Map<Object, TextEditingController> _ctrl = {};

  AppModel get m => widget.model;
  late final bool _spam = isSpamRule(widget.rule);

  @override
  void initState() {
    super.initState();
    if (_conds.isEmpty) _conds.add({'field': 'from', 'op': 'contains', 'value': ''});
    if (_acts.isEmpty) _acts.add({'type': 'tag', 'tags': <String>[]});
  }

  TextEditingController _c(Object key, String text) => _ctrl.putIfAbsent(key, () => TextEditingController(text: text));

  Map<String, dynamic> _bodyJson() => {
        'name': _name.text.trim(),
        'account_id': _account,
        'enabled': _enabled,
        'match_all': _matchAll,
        'conditions': _conds,
        'actions': _acts,
        'stop': _stop,
      };

  Future<void> _previewIt() async {
    setState(() {
      _busy = true;
      _error = '';
      _preview = '';
    });
    try {
      final j = await m.api.sendJson('POST', '/mail/rules/preview', _bodyJson());
      setState(() {
        _preview = '${j['description'] ?? ''}\nMatches ${j['matched'] ?? 0} of ${j['scanned'] ?? 0} messages checked.';
        final ex = ((j['examples'] as List?) ?? const []).whereType<Map<String, dynamic>>().take(4);
        for (final e in ex) {
          _preview += '\n• ${e['from'] ?? ''}: ${e['subject'] ?? ''}';
        }
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    setState(() => _busy = false);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Give the rule a name.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final id = widget.rule?['id'];
      await m.api.sendJson(id == null ? 'POST' : 'PUT', id == null ? '/mail/rules' : '/mail/rules/$id', _bodyJson());
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Widget _valueEditor(Map<String, dynamic> c) {
    final field = '${c['field']}';
    final value = '${c['value'] ?? ''}';
    DropdownButtonFormField<String> drop(Map<String, String> items, String fallback) => DropdownButtonFormField<String>(
          value: items.containsKey(value) ? value : null,
          isDense: true,
          decoration: const InputDecoration(isDense: true),
          items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => c['value'] = v ?? fallback),
        );
    switch (field) {
      case 'has_attachment' || 'starred':
        return drop({'true': 'yes', 'false': 'no'}, 'true');
      case 'importance':
        return drop({'1': 'important', '0': 'normal', '-1': 'low'}, '0');
      case 'folder':
        return drop({for (final b in m.mailboxes) b.id: '${b.label} (${m.accounts.where((a) => a.id == b.accountId).map((a) => a.label).join()})'}, '');
      default:
        return TextField(
          controller: _c(c, value),
          decoration: InputDecoration(isDense: true, hintText: field == 'size_kb' ? 'kilobytes' : (field == 'tag' ? 'tag' : 'text')),
          onChanged: (v) => c['value'] = v,
        );
    }
  }

  Widget _actionExtra(Map<String, dynamic> a) {
    switch ('${a['type']}') {
      case 'importance':
        return DropdownButtonFormField<int>(
          value: (a['importance'] as num?)?.toInt() ?? 0,
          isDense: true,
          decoration: const InputDecoration(isDense: true),
          items: const [
            DropdownMenuItem(value: 1, child: Text('important')),
            DropdownMenuItem(value: 0, child: Text('normal')),
            DropdownMenuItem(value: -1, child: Text('low')),
          ],
          onChanged: (v) => setState(() => a['importance'] = v ?? 0),
        );
      case 'tag' || 'untag':
        return TextField(
          controller: _c(a, ((a['tags'] as List?) ?? const []).join(', ')),
          decoration: const InputDecoration(isDense: true, hintText: 'tags, separated by commas'),
          onChanged: (v) => a['tags'] = v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        );
      case 'move':
        return DropdownButtonFormField<String>(
          value: m.mailboxes.any((b) => b.id == a['mailbox_id']) ? a['mailbox_id'] as String : null,
          isDense: true,
          decoration: const InputDecoration(isDense: true),
          items: [for (final b in m.mailboxes) DropdownMenuItem(value: b.id, child: Text('${b.label} (${m.accounts.where((x) => x.id == b.accountId).map((x) => x.label).join()})'))],
          onChanged: (v) => setState(() => a['mailbox_id'] = v ?? ''),
        );
      case 'delete':
        return CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Also on the mail server'),
          value: a['from_server'] == true,
          onChanged: (v) => setState(() => a['from_server'] = v ?? false),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(widget.rule?['id'] != null ? 'Edit rule' : (_spam ? 'New spam rule' : 'New rule'), style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 8),
            if (m.accounts.length > 1)
              DropdownButtonFormField<String>(
                value: m.accounts.any((a) => a.id == _account) ? _account : '',
                decoration: const InputDecoration(labelText: 'Applies to'),
                items: [const DropdownMenuItem(value: '', child: Text('All accounts')), for (final a in m.accounts) DropdownMenuItem(value: a.id, child: Text(a.label))],
                onChanged: (v) => setState(() => _account = v ?? ''),
              ),
            const SizedBox(height: 14),
            Row(children: [
              Text('When', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(width: 10),
              SegmentedButton<bool>(
                segments: const [ButtonSegment(value: true, label: Text('all match')), ButtonSegment(value: false, label: Text('any matches'))],
                selected: {_matchAll},
                onSelectionChanged: (s) => setState(() => _matchAll = s.first),
              ),
            ]),
            for (final c in _conds)
              Padding(
                key: ObjectKey(c),
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      value: '${c['field']}',
                      isDense: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [for (final e in _fields.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                      onChanged: (v) => setState(() {
                        c['field'] = v;
                        c['op'] = _opsFor(v!).keys.first;
                        c['value'] = v == 'has_attachment' || v == 'starred' ? 'true' : (v == 'importance' ? '0' : '');
                        _ctrl.remove(c);
                      }),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      value: _opsFor('${c['field']}').containsKey(c['op']) ? '${c['op']}' : _opsFor('${c['field']}').keys.first,
                      isDense: true,
                      decoration: const InputDecoration(isDense: true),
                      items: [for (final e in _opsFor('${c['field']}').entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                      onChanged: (v) => setState(() => c['op'] = v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(flex: 4, child: _valueEditor(c)),
                  IconButton(tooltip: 'Remove', icon: const Icon(Icons.remove_circle_outline), onPressed: _conds.length > 1 ? () => setState(() => _conds.remove(c)) : null),
                ]),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(onPressed: () => setState(() => _conds.add({'field': 'from', 'op': 'contains', 'value': ''})), icon: const Icon(Icons.add), label: const Text('Condition')),
            ),
            const SizedBox(height: 8),
            Text('Then', style: Theme.of(context).textTheme.titleSmall),
            if (_spam)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SegmentedButton<String>(
                    segments: const [ButtonSegment(value: 'spam', label: Text('It is spam')), ButtonSegment(value: 'not_spam', label: Text('It is never spam'))],
                    selected: {'${_acts.first['type']}'},
                    onSelectionChanged: (s) => setState(() => _acts = [{'type': s.first}]),
                  ),
                ),
              )
            else ...[
              for (final a in _acts)
                Padding(
                  key: ObjectKey(a),
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Expanded(
                      flex: 4,
                      child: DropdownButtonFormField<String>(
                        value: '${a['type']}',
                        isDense: true,
                        decoration: const InputDecoration(isDense: true),
                        items: [for (final e in _actionTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                        onChanged: (v) => setState(() {
                          a
                            ..clear()
                            ..['type'] = v;
                          _ctrl.remove(a);
                        }),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(flex: 5, child: _actionExtra(a)),
                    IconButton(tooltip: 'Remove', icon: const Icon(Icons.remove_circle_outline), onPressed: _acts.length > 1 ? () => setState(() => _acts.remove(a)) : null),
                  ]),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => setState(() => _acts.add({'type': 'seen'})), icon: const Icon(Icons.add), label: const Text('Action')),
              ),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Stop here: later rules do not see the message'), value: _stop, onChanged: (v) => setState(() => _stop = v)),
            ],
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Rule is on'), value: _enabled, onChanged: (v) => setState(() => _enabled = v)),
            if (_preview.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: SelectableText(_preview)),
            if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: _busy ? null : _previewIt, child: const Text('Preview')),
        ]),
      ]),
    );
  }
}
