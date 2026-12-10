import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import 'page.dart';
import 'util.dart';

class _Turn {
  _Turn(this.question);
  final String question;
  String text = '';
  bool thinking = false;
  String status = '';
  String error = '';
  bool done = false;
  String note = '';
  List<Map<String, dynamic>> sources = [];
  Map<String, dynamic>? proposal;
  String proposalResult = '';
}

/// Ask AI: questions about your mail, answered by the assistant your
/// administrator set up (a model on your own server).
class AiPage extends StatefulWidget {
  const AiPage({super.key, required this.model, this.mailboxId, this.accountId});
  final AppModel model;
  final String? mailboxId; // limit the question to this folder
  final String? accountId; // or to this account
  @override
  State<AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<AiPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Turn> _turns = [];
  Map<String, dynamic>? _status;
  String _statusError = '';
  bool _busy = false;
  bool _aboutMessage = false;
  bool _inFolder = false;

  AppModel get m => widget.model;

  String _folderName() {
    final id = widget.mailboxId ?? m.mailboxId;
    final b = m.mailboxes.where((b) => b.id == id);
    return b.isEmpty ? 'this folder' : b.first.label;
  }

  @override
  void initState() {
    super.initState();
    _aboutMessage = m.openId != null && widget.mailboxId == null && widget.accountId == null;
    _inFolder = widget.mailboxId != null;
    m.api.getJson('/ai/status').then((j) {
      if (mounted) setState(() => _status = j is Map<String, dynamic> ? j : {});
    }).catchError((e) {
      if (mounted) setState(() => _statusError = '$e');
    });
  }

  Future<void> _ask() async {
    final q = _input.text.trim();
    if (q.isEmpty || _busy) return;
    final t = _Turn(q);
    setState(() {
      _turns.add(t);
      _busy = true;
      _input.clear();
    });
    final folder = widget.mailboxId ?? m.mailboxId;
    final box = _inFolder && folder != null ? folder : '';
    var account = widget.accountId ?? '';
    if (box.isNotEmpty) {
      for (final b in m.mailboxes) {
        if (b.id == box) account = b.accountId;
      }
    }
    try {
      final done = await m.api.stream(
        '/ai/ask',
        {'question': q, 'account_id': account, 'mailbox_id': box, 'message_id': _aboutMessage ? (m.openId ?? '') : ''},
        onText: (text, thinking) {
          if (!mounted) return;
          setState(() {
            t.text = text;
            t.thinking = thinking;
          });
          _toEnd();
        },
        onStatus: (s) {
          if (mounted) setState(() => t.status = s);
        },
      );
      if (!mounted) return;
      setState(() {
        t.text = (done['answer'] as String?) ?? t.text;
        t.note = (done['search_note'] as String?) ?? '';
        t.sources = ((done['sources'] as List?) ?? const []).whereType<Map<String, dynamic>>().toList();
        final p = done['proposal'];
        if (p is Map<String, dynamic>) t.proposal = p;
        t.done = true;
        t.thinking = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => t.error = e.message);
    }
    if (mounted) setState(() => _busy = false);
    _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _proposal(_Turn t, bool confirmIt) async {
    final id = (t.proposal?['id'] as String?) ?? '';
    if (id.isEmpty) return;
    try {
      if (confirmIt) {
        final r = await m.api.sendJson('POST', '/ai/proposals/$id');
        final o = r is Map ? r['outcome'] : null;
        setState(() {
          t.proposalResult = o is Map ? 'Done: ${o['changed'] ?? 0} of ${o['matched'] ?? 0} messages changed.' : 'Done.';
        });
        m.refreshAll();
      } else {
        await m.api.sendJson('DELETE', '/ai/proposals/$id');
        setState(() => t.proposalResult = 'Discarded.');
      }
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final available = _status?['available'] == true;
    return AppPage(
      title: 'Ask AI',
      actions: [
        if (_status?['model'] != null && '${_status?['model']}'.isNotEmpty) Text('${_status?['model']}', style: Theme.of(context).textTheme.bodySmall),
      ],
      child: Column(children: [
        Expanded(
          child: _status == null && _statusError.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : !available
                  ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_statusError.isNotEmpty ? _statusError : 'The assistant is not available. ${_status?['reason'] ?? ''}')))
                  : _turns.isEmpty
                      ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Ask about your mail: "What did the bank write last week?", "Tag all newsletters", "Summarize the open message".', textAlign: TextAlign.center)))
                      : ListView(
                          controller: _scroll,
                          padding: const EdgeInsets.all(16),
                          children: [for (final t in _turns) _turn(t, scheme)],
                        ),
        ),
        if (available)
          Material(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                Row(children: [
                  FilterChip(
                    avatar: const Icon(Icons.mail_outline, size: 16),
                    label: const Text('Open message'),
                    selected: _aboutMessage,
                    onSelected: m.openId == null ? null : (v) => setState(() => _aboutMessage = v),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    avatar: const Icon(Icons.folder_outlined, size: 16),
                    label: Text('Only in ${(widget.mailboxId ?? m.mailboxId) == null ? 'all mail' : _folderName()}'),
                    selected: _inFolder,
                    onSelected: (widget.mailboxId ?? m.mailboxId) == null ? null : (v) => setState(() => _inFolder = v),
                  ),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 5,
                      decoration: const InputDecoration(hintText: 'Ask a question…', border: OutlineInputBorder(), isDense: true),
                      onSubmitted: (_) => _ask(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(tooltip: 'Ask', onPressed: _busy ? null : _ask, icon: const Icon(Icons.send)),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _turn(_Turn t, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(t.question),
          ),
        ),
        const SizedBox(height: 8),
        if (t.error.isNotEmpty) Text(t.error, style: TextStyle(color: scheme.error)),
        if (t.thinking || (t.text.isEmpty && t.error.isEmpty && !t.done))
          Row(children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text(t.status.isNotEmpty ? t.status : 'Thinking…'),
          ]),
        if (t.text.isNotEmpty) SelectableText(t.text, style: const TextStyle(height: 1.45)),
        if (t.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(t.note, style: Theme.of(context).textTheme.bodySmall)),
        if (t.sources.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Messages used', style: Theme.of(context).textTheme.labelMedium),
          for (final s in t.sources)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Text('[${s['ref'] ?? ''}]'),
              title: Text('${s['subject'] ?? '(no subject)'}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${(s['from_name'] ?? '').toString().isNotEmpty ? s['from_name'] : s['from_address'] ?? ''} · ${shortDate('${s['date'] ?? ''}')}'),
              onTap: () {
                Navigator.pop(context);
                m.open('${s['id']}');
              },
            ),
        ],
        if (t.proposal != null) _proposalCard(t, scheme),
      ]),
    );
  }

  Widget _proposalCard(_Turn t, ColorScheme scheme) {
    final p = t.proposal!;
    final err = (p['error'] as String?) ?? '';
    final examples = ((p['examples'] as List?) ?? const []).whereType<Map<String, dynamic>>().take(5).toList();
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['name'] ?? 'Proposed change'}', style: Theme.of(context).textTheme.titleSmall),
          if (('${p['description'] ?? ''}').isNotEmpty) Text('${p['description']}'),
          const SizedBox(height: 4),
          Text('Matches ${p['matched'] ?? 0} of ${p['scanned'] ?? 0} messages checked.', style: Theme.of(context).textTheme.bodySmall),
          for (final e in examples) Text('• ${e['from'] ?? ''}: ${e['subject'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
          if (err.isNotEmpty) Text(err, style: TextStyle(color: scheme.error)),
          const SizedBox(height: 8),
          if (t.proposalResult.isNotEmpty)
            Text(t.proposalResult)
          else if (err.isEmpty)
            Row(children: [
              FilledButton(onPressed: () => _proposal(t, true), child: const Text('Do it')),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: () => _proposal(t, false), child: const Text('Discard')),
            ]),
        ]),
      ),
    );
  }
}

/// Streams a summary of a message into a dialog.
Future<void> showSummary(BuildContext context, AppModel m, String messageId) {
  return showDialog<void>(context: context, builder: (c) => _SummaryDialog(model: m, messageId: messageId));
}

class _SummaryDialog extends StatefulWidget {
  const _SummaryDialog({required this.model, required this.messageId});
  final AppModel model;
  final String messageId;
  @override
  State<_SummaryDialog> createState() => _SummaryDialogState();
}

class _SummaryDialogState extends State<_SummaryDialog> {
  String _text = '';
  String _error = '';
  bool _done = false;

  @override
  void initState() {
    super.initState();
    widget.model.api.stream('/ai/summarize', {'message_id': widget.messageId}, onText: (t, _) {
      if (mounted) setState(() => _text = t);
    }).then((d) {
      if (mounted) {
        setState(() {
          _text = (d['summary'] as String?) ?? _text;
          _done = true;
        });
      }
    }).catchError((e) {
      if (mounted) setState(() => _error = '$e');
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Summary'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: _error.isNotEmpty
                ? Text(_error)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (!_done) const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    SelectableText(_text),
                  ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      );
}

/// Asks what the reply should say, has the assistant write it, and returns
/// the text (or null).
Future<String?> aiDraft(BuildContext context, AppModel m, String messageId) async {
  final c = TextEditingController();
  final instruction = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Draft a reply with AI'),
      content: SizedBox(
        width: 460,
        child: TextField(
          controller: c,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'What should the reply say? (e.g. "decline politely")', border: OutlineInputBorder()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Write')),
      ],
    ),
  );
  if (instruction == null || !context.mounted) return null;
  var shown = '';
  final ValueNotifier<String> live = ValueNotifier('');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(valueListenable: live, builder: (_, v, __) => Text(v.isEmpty ? 'Writing the reply…' : '${v.length} characters written…')),
        ]),
      ),
    ),
  );
  String? result;
  try {
    final d = await m.api.stream('/ai/draft', {'message_id': messageId, 'instruction': instruction}, onText: (t, _) => live.value = t);
    result = (d['body'] as String?) ?? live.value;
    shown = result;
  } on ApiException catch (e) {
    if (context.mounted) snack(context, e.message);
  }
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  return shown.isEmpty ? null : result;
}
