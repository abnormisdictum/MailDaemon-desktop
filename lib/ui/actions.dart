import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../model.dart';
import '../models.dart';
import 'util.dart';

/// Message actions shared by the list, the selection bar and the reader, so
/// they mean the same thing wherever they start.

Future<void> deleteMessages(BuildContext context, AppModel m, List<String> ids) async {
  final one = ids.length == 1;
  final choice = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(one ? 'Delete this message?' : 'Delete ${ids.length} messages?'),
      content: const Text('Delete them only in MailDaemon, or on the mail server as well?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Keep')),
        TextButton(onPressed: () => Navigator.pop(c, 'local'), child: const Text('Only in MailDaemon')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error), onPressed: () => Navigator.pop(c, 'server'), child: const Text('Everywhere')),
      ],
    ),
  );
  if (choice == null) return;
  final err = await m.act('delete', ids: ids, extra: {'from_server': choice == 'server'});
  if (err != null && context.mounted) snack(context, err);
}

Future<void> setImportance(BuildContext context, AppModel m, List<String> ids, {int? current}) async {
  final v = await showDialog<int>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Importance'),
      children: [
        for (final (value, label, icon) in const [
          (1, 'High importance', Icons.keyboard_double_arrow_up),
          (0, 'Normal importance', Icons.drag_handle),
          (-1, 'Low importance', Icons.keyboard_double_arrow_down),
        ])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, value),
            child: Row(children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(label)),
              if (current == value) const Icon(Icons.check, size: 18),
            ]),
          ),
      ],
    ),
  );
  if (v == null) return;
  final err = await m.act('importance', ids: ids, extra: {'importance': v});
  if (err != null && context.mounted) snack(context, err);
}

/// Edits tags: for one message, a check box per tag; for several, add or
/// remove a tag on all of them.
Future<void> editTags(BuildContext context, AppModel m, List<String> ids, {List<String> current = const []}) {
  return showDialog<void>(
    context: context,
    builder: (c) => _TagsDialog(model: m, ids: ids, current: current),
  );
}

class _TagsDialog extends StatefulWidget {
  const _TagsDialog({required this.model, required this.ids, required this.current});
  final AppModel model;
  final List<String> ids, current;
  @override
  State<_TagsDialog> createState() => _TagsDialogState();
}

class _TagsDialogState extends State<_TagsDialog> {
  late final Set<String> _mine = widget.current.toSet();
  late final Set<String> _known = {for (final t in widget.model.tags) t.tag, ...widget.current};
  final _new = TextEditingController();
  String _error = '';
  bool get _single => widget.ids.length == 1;

  Future<void> _apply(bool add, String tag) async {
    setState(() => _error = '');
    final err = await widget.model.act(add ? 'tag' : 'untag', ids: widget.ids, extra: {'tags': [tag]});
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
    } else if (_single) {
      setState(() => add ? _mine.add(tag) : _mine.remove(tag));
    } else {
      Navigator.pop(context);
    }
  }

  void _add() {
    final t = _new.text.trim().toLowerCase();
    if (t.isEmpty) return;
    _known.add(t);
    _new.clear();
    _apply(true, t);
  }

  @override
  Widget build(BuildContext context) {
    final tags = _known.toList()..sort();
    return AlertDialog(
      title: Text(_single ? 'Tags' : 'Tags for ${widget.ids.length} messages'),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Flexible(
            child: tags.isEmpty
                ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No tags yet.'))
                : ListView(shrinkWrap: true, children: [
                    for (final t in tags)
                      if (_single)
                        CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _mine.contains(t),
                          title: Text(t),
                          onChanged: (v) => _apply(v == true, t),
                        )
                      else
                        ListTile(
                          dense: true,
                          title: Text(t),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(tooltip: 'Add "$t"', icon: const Icon(Icons.label_outline), onPressed: () => _apply(true, t)),
                            IconButton(tooltip: 'Remove "$t"', icon: const Icon(Icons.label_off_outlined), onPressed: () => _apply(false, t)),
                          ]),
                        ),
                  ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _new,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'New tag', border: OutlineInputBorder(), isDense: true, counterText: ''),
                onSubmitted: (_) => _add(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _add, child: const Text('Add')),
          ]),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 8),
          Text('Tags are kept in MailDaemon; mail servers do not store them.', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

/// Moves messages to a folder of their own account (IMAP accounts only).
Future<void> moveMessages(BuildContext context, AppModel m, List<String> ids, {required Set<String> accountIds, String? currentMailbox}) async {
  final accounts = m.accounts.where((a) => accountIds.contains(a.id) && a.imap).toList();
  final target = await showDialog<Mailbox>(
    context: context,
    builder: (c) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 8), child: Align(alignment: Alignment.centerLeft, child: Text('Move to', style: Theme.of(c).textTheme.titleLarge))),
          Flexible(
            child: accounts.isEmpty
                ? const Padding(padding: EdgeInsets.all(20), child: Text('No folders to move to.'))
                : ListView(shrinkWrap: true, children: [
                    for (final a in accounts) ...[
                      if (accounts.length > 1)
                        Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 2), child: Text(a.label.toUpperCase(), style: Theme.of(c).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700))),
                      for (final r in folderTree(m.mailboxes.where((b) => b.accountId == a.id && !b.local).toList()))
                        if (r.box.id != currentMailbox)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.only(left: 20 + r.depth * 16.0, right: 20),
                            leading: Icon(roleIcon(r.box.role), size: 18),
                            title: Text(r.box.label),
                            onTap: () => Navigator.pop(c, r.box),
                          ),
                    ],
                  ]),
          ),
          Padding(padding: const EdgeInsets.all(8), child: Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')))),
        ]),
      ),
    ),
  );
  if (target == null) return;
  final err = await m.act('move', ids: ids, extra: {'mailbox_id': target.id});
  if (err != null && context.mounted) snack(context, err);
}

/// Saves the message as an .eml file.
Future<void> downloadOriginal(BuildContext context, AppModel m, String id, String subject) async {
  try {
    final base = subject.trim().isEmpty ? 'message' : subject.trim().replaceAll(RegExp(r'[^\w .-]'), '_');
    final name = '${base.length > 60 ? base.substring(0, 60) : base}.eml';
    final loc = await getSaveLocation(suggestedName: name);
    if (loc == null) return;
    final Uint8List bytes = await m.api.fetch('/mail/messages/$id/raw', maxBytes: 200 * 1024 * 1024);
    await XFile.fromData(bytes, name: name, mimeType: 'message/rfc822').saveTo(loc.path);
    if (context.mounted) snack(context, 'Saved $name');
  } catch (e) {
    if (context.mounted) snack(context, 'Could not save the message: $e');
  }
}
