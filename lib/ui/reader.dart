import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../html_view.dart';
import '../model.dart';
import '../models.dart';
import 'ai.dart';
import 'compose.dart';
import 'util.dart';

class ReaderPane extends StatelessWidget {
  const ReaderPane({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final m = model;
    if (m.openId == null) {
      return const Material(child: Center(child: Text('Select a message to read it')));
    }
    final d = m.detail;
    if (d == null) {
      return Material(
        child: Column(children: [
          _back(context),
          Expanded(child: Center(child: m.detailError.isNotEmpty ? Text(m.detailError) : const CircularProgressIndicator())),
        ]),
      );
    }
    return Material(
      child: Column(children: [
        _toolbar(context, d),
        const Divider(height: 1),
        Expanded(
          child: SelectionArea(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Text(d.subjectText, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              _header(context, d),
              if (d.tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, children: [for (final t in d.tags) Chip(label: Text('#$t'), visualDensity: VisualDensity.compact)]),
                ),
              if (d.format == 'html' && d.remote > 0 && !m.showExternal && !m.store.externalImages)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
                  child: Row(children: [
                    Expanded(child: Text('Images from other sites are blocked${d.trackers > 0 ? ' (${d.trackers} trackers)' : ''}.')),
                    TextButton(onPressed: m.loadExternalImages, child: const Text('Load images')),
                  ]),
                ),
              const Divider(height: 24),
              if (d.format == 'html' && m.detailHtml != null)
                HtmlBody(source: m.detailHtml!, api: m.api, onLink: (u) => openLink(context, u))
              else
                Text(d.textBody, style: const TextStyle(height: 1.4)),
              if (d.attachments.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Attachments', style: Theme.of(context).textTheme.labelLarge),
                for (final p in d.attachments)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.attach_file),
                    title: Text(p.filename.isEmpty ? p.contentType : p.filename),
                    subtitle: Text('${p.contentType} · ${sizeText(p.size)}'),
                    trailing: const Icon(Icons.download),
                    onTap: () => _save(context, p),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _back(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(padding: const EdgeInsets.all(4), child: IconButton(icon: const Icon(Icons.arrow_back), onPressed: model.closeMessage)),
      );

  Widget _header(BuildContext context, MessageDetail d) {
    String names(String f) => d.addressesOf(f).map((a) => a.display).join(', ');
    final to = names('to');
    final cc = names('cc');
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${d.fromName.isNotEmpty ? '${d.fromName} ' : ''}<${d.fromAddress}>', style: const TextStyle(fontWeight: FontWeight.w600)),
      Text(longDate(d.date), style: small),
      if (to.isNotEmpty) Text('To: $to', style: small),
      if (cc.isNotEmpty) Text('Cc: $cc', style: small),
    ]);
  }

  Widget _toolbar(BuildContext context, MessageDetail d) {
    final m = model;
    Future<void> run(String type) async {
      final err = await m.act(type, ids: [d.id]);
      if (err != null && context.mounted) snack(context, err);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(children: [
        IconButton(tooltip: 'Close', icon: const Icon(Icons.arrow_back), onPressed: m.closeMessage),
        IconButton(tooltip: 'Reply', icon: const Icon(Icons.reply), onPressed: () => showCompose(context, m, ComposeInit.reply(d, m, all: false))),
        IconButton(tooltip: 'Reply all', icon: const Icon(Icons.reply_all), onPressed: () => showCompose(context, m, ComposeInit.reply(d, m, all: true))),
        IconButton(tooltip: 'Forward', icon: const Icon(Icons.forward), onPressed: () => showCompose(context, m, ComposeInit.forward(d))),
        if (m.aiAvailable) ...[
          IconButton(tooltip: 'Summarize with AI', icon: const Icon(Icons.auto_awesome_outlined), onPressed: () => showSummary(context, m, d.id)),
          IconButton(
            tooltip: 'Draft a reply with AI',
            icon: const Icon(Icons.edit_note),
            onPressed: () async {
              final text = await aiDraft(context, m, d.id);
              if (text != null && context.mounted) showCompose(context, m, ComposeInit.reply(d, m, all: false, draft: text));
            },
          ),
        ],
        const Spacer(),
        IconButton(tooltip: d.starred ? 'Remove star' : 'Star', icon: Icon(d.starred ? Icons.star : Icons.star_border), onPressed: () => run(d.starred ? 'unstar' : 'star')),
        IconButton(tooltip: 'Mark as unread', icon: const Icon(Icons.mark_email_unread_outlined), onPressed: () async {
          final err = await m.setSeen(d.id, false);
          if (err != null && context.mounted) snack(context, err);
        }),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            final choice = await showDialog<String>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Delete this message?'),
                content: const Text('Delete it only in MailDaemon, or on the mail server as well?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c), child: const Text('Keep')),
                  TextButton(onPressed: () => Navigator.pop(c, 'local'), child: const Text('Only in MailDaemon')),
                  FilledButton(onPressed: () => Navigator.pop(c, 'server'), child: const Text('Everywhere')),
                ],
              ),
            );
            if (choice == null) return;
            final err = await m.deleteOne(d.id, fromServer: choice == 'server');
            if (err != null && context.mounted) snack(context, err);
          },
        ),
      ]),
    );
  }

  Future<void> _save(BuildContext context, Part p) async {
    try {
      final name = p.filename.isEmpty ? 'attachment' : p.filename;
      final loc = await getSaveLocation(suggestedName: name);
      if (loc == null) return;
      final Uint8List bytes = await model.api.fetch('/mail/parts/${p.id}/content', maxBytes: 200 * 1024 * 1024);
      await XFile.fromData(bytes, name: name, mimeType: p.contentType).saveTo(loc.path);
      if (context.mounted) snack(context, 'Saved $name');
    } catch (e) {
      if (context.mounted) snack(context, 'Could not save the file: $e');
    }
  }
}
