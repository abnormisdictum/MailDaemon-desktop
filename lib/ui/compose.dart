import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import '../models.dart';
import 'util.dart';

class ComposeInit {
  ComposeInit({
    required this.accountId,
    this.to = '',
    this.cc = '',
    this.subject = '',
    this.body = '',
    this.inReplyTo = '',
    this.references = '',
  });
  final String accountId, to, cc, subject, body, inReplyTo, references;

  static String _quote(MessageDetail d) {
    final who = d.fromName.isNotEmpty ? d.fromName : d.fromAddress;
    final quoted = d.textBody.split('\n').map((l) => '> $l').join('\n');
    return '\n\nOn ${longDate(d.date)}, $who wrote:\n$quoted\n';
  }

  factory ComposeInit.reply(MessageDetail d, AppModel m, {required bool all, String draft = ''}) {
    final mine = m.accounts.map((a) => a.email.toLowerCase()).toSet();
    final others = <String>[];
    if (all) {
      for (final a in [...d.addressesOf('to'), ...d.addressesOf('cc')]) {
        if (!mine.contains(a.address.toLowerCase()) && a.address.toLowerCase() != d.fromAddress.toLowerCase()) others.add(a.address);
      }
    }
    final re = d.subject.toLowerCase().startsWith('re:') ? d.subject : 'Re: ${d.subject}';
    return ComposeInit(
      accountId: d.accountId,
      to: d.fromAddress,
      cc: others.join(', '),
      subject: re,
      body: draft.isEmpty ? _quote(d) : '$draft\n${_quote(d)}',
      inReplyTo: d.messageId,
      references: '${d.references} ${d.messageId}'.trim(),
    );
  }

  factory ComposeInit.forward(MessageDetail d) {
    final fwd = d.subject.toLowerCase().startsWith('fwd:') ? d.subject : 'Fwd: ${d.subject}';
    return ComposeInit(
      accountId: d.accountId,
      subject: fwd,
      body: '\n\n---------- Forwarded message ----------\nFrom: ${d.fromName} <${d.fromAddress}>\nDate: ${longDate(d.date)}\nSubject: ${d.subject}\n\n${d.textBody}\n',
    );
  }
}

Future<void> showCompose(BuildContext context, AppModel model, ComposeInit init) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 680),
        child: ComposeForm(model: model, init: init),
      ),
    ),
  );
}

class _Attached {
  _Attached(this.name, this.type, this.bytes);
  final String name, type;
  final List<int> bytes;
}

class ComposeForm extends StatefulWidget {
  const ComposeForm({super.key, required this.model, required this.init});
  final AppModel model;
  final ComposeInit init;
  @override
  State<ComposeForm> createState() => _ComposeFormState();
}

class _ComposeFormState extends State<ComposeForm> {
  late final TextEditingController _to = TextEditingController(text: widget.init.to);
  late final TextEditingController _cc = TextEditingController(text: widget.init.cc);
  final _bcc = TextEditingController();
  late final TextEditingController _subject = TextEditingController(text: widget.init.subject);
  late final TextEditingController _body = TextEditingController(text: widget.init.body);
  late String _account = widget.model.accounts.any((a) => a.id == widget.init.accountId)
      ? widget.init.accountId
      : (widget.model.accounts.isNotEmpty ? widget.model.accounts.first.id : '');
  final List<_Attached> _files = [];
  bool _showCc = false;
  bool _busy = false;
  String _error = '';

  static const _maxTotal = 20 * 1024 * 1024;

  Future<void> _attach() async {
    final picked = await openFiles();
    for (final f in picked) {
      final bytes = await f.readAsBytes();
      final total = _files.fold<int>(0, (a, b) => a + b.bytes.length) + bytes.length;
      if (total > _maxTotal) {
        setState(() => _error = 'Attachments can be 20 MB in total.');
        return;
      }
      setState(() => _files.add(_Attached(f.name, f.mimeType ?? 'application/octet-stream', bytes)));
    }
  }

  Future<void> _send() async {
    if (_to.text.trim().isEmpty) {
      setState(() => _error = 'Add a recipient.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final r = await widget.model.api.sendMail(
        accountId: _account,
        to: _to.text.trim(),
        cc: _cc.text.trim(),
        bcc: _bcc.text.trim(),
        subject: _subject.text,
        body: _body.text,
        inReplyTo: widget.init.inReplyTo,
        references: widget.init.references,
        attachments: [for (final f in _files) {'filename': f.name, 'content_type': f.type, 'data': base64Encode(f.bytes)}],
      );
      final warning = (r['warning'] as String?) ?? '';
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(warning.isEmpty ? 'Message sent' : 'Sent. $warning')));
      widget.model.refreshAll();
    } on ApiException catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Future<void> _close() async {
    final empty = _body.text.trim().isEmpty && _to.text.trim().isEmpty && _subject.text.trim().isEmpty;
    final changed = _body.text != widget.init.body || _to.text != widget.init.to || _subject.text != widget.init.subject;
    if (empty || !changed || await confirm(context, 'Discard this message?', 'It has not been sent and is not saved.', yes: 'Discard')) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('New message', style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: _busy ? null : _close),
        ]),
        if (m.accounts.length > 1)
          DropdownButtonFormField<String>(
            value: _account,
            decoration: const InputDecoration(labelText: 'From', isDense: true),
            items: [for (final a in m.accounts) DropdownMenuItem(value: a.id, child: Text('${a.label} <${a.email}>'))],
            onChanged: (v) => setState(() => _account = v ?? _account),
          ),
        TextField(
          controller: _to,
          decoration: InputDecoration(
            labelText: 'To',
            isDense: true,
            suffixIcon: TextButton(onPressed: () => setState(() => _showCc = !_showCc), child: const Text('Cc/Bcc')),
          ),
        ),
        if (_showCc || _cc.text.isNotEmpty) ...[
          TextField(controller: _cc, decoration: const InputDecoration(labelText: 'Cc', isDense: true)),
          TextField(controller: _bcc, decoration: const InputDecoration(labelText: 'Bcc', isDense: true)),
        ],
        TextField(controller: _subject, decoration: const InputDecoration(labelText: 'Subject', isDense: true)),
        const SizedBox(height: 8),
        Flexible(
          child: TextField(
            controller: _body,
            maxLines: null,
            minLines: 12,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(border: OutlineInputBorder(), alignLabelWithHint: true),
          ),
        ),
        if (_files.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 6, children: [
              for (final f in _files)
                InputChip(
                  label: Text('${f.name} (${sizeText(f.bytes.length)})'),
                  onDeleted: () => setState(() => _files.remove(f)),
                ),
            ]),
          ),
        if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 8),
        Row(children: [
          FilledButton.icon(onPressed: _busy ? null : _send, icon: const Icon(Icons.send), label: Text(_busy ? 'Sending…' : 'Send')),
          const SizedBox(width: 8),
          OutlinedButton.icon(onPressed: _busy ? null : _attach, icon: const Icon(Icons.attach_file), label: const Text('Attach')),
        ]),
      ]),
    );
  }
}
