import 'package:flutter/material.dart';

import '../model.dart';
import '../models.dart';
import 'compose.dart';
import 'reader.dart';
import 'settings.dart';
import 'util.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) => LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 1000;
        final medium = c.maxWidth >= 700;
        final sidebar = Sidebar(model: model);
        final list = ListPane(model: model);
        final reader = ReaderPane(model: model);
        if (wide) {
          return Scaffold(
            body: Row(children: [
              SizedBox(width: 240, child: sidebar),
              const VerticalDivider(width: 1),
              SizedBox(width: 390, child: list),
              const VerticalDivider(width: 1),
              Expanded(child: reader),
            ]),
          );
        }
        if (medium) {
          return Scaffold(
            drawer: Drawer(child: sidebar),
            body: Row(children: [
              SizedBox(width: 360, child: list),
              const VerticalDivider(width: 1),
              Expanded(child: reader),
            ]),
          );
        }
        // Narrow: one pane at a time.
        return Scaffold(
          drawer: Drawer(child: sidebar),
          body: model.openId != null ? reader : list,
        );
      }),
    );
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.model});
  final AppModel model;

  Widget _item(BuildContext context, {required IconData icon, required String label, int count = 0, required bool selected, required VoidCallback onTap}) {
    return ListTile(
      dense: true,
      selected: selected,
      leading: Icon(icon, size: 20),
      title: Text(label, overflow: TextOverflow.ellipsis),
      trailing: count > 0 ? Text('$count', style: const TextStyle(fontWeight: FontWeight.bold)) : null,
      onTap: () {
        onTap();
        final s = Scaffold.maybeOf(context);
        if (s != null && s.isDrawerOpen) Navigator.pop(context);
      },
    );
  }

  IconData _icon(String role) => switch (role) {
        'inbox' => Icons.inbox_outlined,
        'sent' => Icons.send_outlined,
        'drafts' => Icons.drafts_outlined,
        'trash' => Icons.delete_outline,
        'junk' => Icons.report_gmailerrorred_outlined,
        'archive' => Icons.archive_outlined,
        _ => Icons.folder_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final m = model;
    final multi = m.accounts.length > 1;
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton.icon(
          onPressed: () => showCompose(context, m, ComposeInit(accountId: m.accounts.isNotEmpty ? m.accounts.first.id : '')),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Compose'),
        ),
      ),
      _item(context, icon: Icons.all_inbox_outlined, label: 'All mail', selected: m.mailboxId == null && m.tag == null, onTap: () => m.pickFolder()),
    ];
    for (final a in m.accounts) {
      if (multi) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
          child: Text(a.label, style: Theme.of(context).textTheme.labelMedium, overflow: TextOverflow.ellipsis),
        ));
      }
      for (final b in m.mailboxes.where((b) => b.accountId == a.id)) {
        children.add(_item(context,
            icon: _icon(b.role), label: b.label, count: b.unseen, selected: m.mailboxId == b.id, onTap: () => m.pickFolder(mailbox: b.id)));
      }
    }
    if (m.tags.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Text('Tags', style: Theme.of(context).textTheme.labelMedium),
      ));
      for (final t in m.tags) {
        children.add(_item(context, icon: Icons.sell_outlined, label: t.tag, count: t.count, selected: m.tag == t.tag, onTap: () => m.pickFolder(tagName: t.tag)));
      }
    }
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SafeArea(
        child: Column(children: [
          Expanded(child: ListView(children: children)),
          const Divider(height: 1),
          ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 10, color: m.live ? Colors.green : Colors.grey),
            title: Text(m.me?.user.email ?? '', overflow: TextOverflow.ellipsis),
            subtitle: Text(m.live ? 'Live updates on' : 'Reconnecting…'),
            trailing: IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => showSettings(context, m),
            ),
          ),
        ]),
      ),
    );
  }
}

class ListPane extends StatefulWidget {
  const ListPane({super.key, required this.model});
  final AppModel model;
  @override
  State<ListPane> createState() => _ListPaneState();
}

class _ListPaneState extends State<ListPane> {
  final _search = TextEditingController();

  AppModel get m => widget.model;

  Future<void> _delete(List<String> ids) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(ids.length == 1 ? 'Delete this message?' : 'Delete ${ids.length} messages?'),
        content: const Text('Delete them only in MailDaemon, or on the mail server as well?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, 'local'), child: const Text('Only in MailDaemon')),
          FilledButton(onPressed: () => Navigator.pop(c, 'server'), child: const Text('Everywhere')),
        ],
      ),
    );
    if (choice == null) return;
    final err = await m.act('delete', ids: ids, extra: {'from_server': choice == 'server'});
    if (err != null && mounted) snack(context, err);
  }

  Future<void> _move(List<String> ids) async {
    final first = m.sections.expand((s) => s.items).where((x) => x.id == ids.first);
    final account = first.isEmpty ? null : first.first.accountId;
    final boxes = m.mailboxes.where((b) => account == null || b.accountId == account).toList();
    final target = await showDialog<Mailbox>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Move to'),
        children: [for (final b in boxes) SimpleDialogOption(onPressed: () => Navigator.pop(c, b), child: Text(b.label))],
      ),
    );
    if (target == null) return;
    final err = await m.act('move', ids: ids, extra: {'mailbox_id': target.id});
    if (err != null && mounted) snack(context, err);
  }

  Future<void> _run(String type, List<String> ids) async {
    final err = await m.act(type, ids: ids);
    if (err != null && mounted) snack(context, err);
  }

  void _menu(Offset pos, MessageSummary msg) async {
    final ids = m.selected.contains(msg.id) ? m.selected.toList() : [msg.id];
    final v = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: const [
        PopupMenuItem(value: 'seen', child: Text('Mark as read')),
        PopupMenuItem(value: 'unseen', child: Text('Mark as unread')),
        PopupMenuItem(value: 'star', child: Text('Star')),
        PopupMenuItem(value: 'unstar', child: Text('Remove star')),
        PopupMenuItem(value: 'move', child: Text('Move to…')),
        PopupMenuItem(value: 'delete', child: Text('Delete…')),
      ],
    );
    if (v == null) return;
    if (v == 'delete') {
      await _delete(ids);
    } else if (v == 'move') {
      await _move(ids);
    } else {
      await _run(v, ids);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sel = m.selected;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      child: Column(children: [
        if (sel.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(children: [
              Builder(builder: (c) {
                final hasDrawer = Scaffold.maybeOf(c)?.hasDrawer ?? false;
                return hasDrawer ? IconButton(icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(c).openDrawer()) : const SizedBox(width: 8);
              }),
              Expanded(child: Text(m.title, style: Theme.of(context).textTheme.titleLarge, overflow: TextOverflow.ellipsis)),
              IconButton(
                tooltip: 'Check for new mail',
                icon: const Icon(Icons.refresh),
                onPressed: () async {
                  await m.syncNow();
                  await m.refreshAll();
                },
              ),
            ]),
          )
        else
          Container(
            color: scheme.secondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
              IconButton(tooltip: 'Clear selection', icon: const Icon(Icons.close), onPressed: m.clearSelection),
              Text('${sel.length} selected'),
              const Spacer(),
              IconButton(tooltip: 'Select all shown', icon: const Icon(Icons.select_all), onPressed: m.selectAllVisible),
              IconButton(tooltip: 'Mark as read', icon: const Icon(Icons.mark_email_read_outlined), onPressed: () => _run('seen', sel.toList())),
              IconButton(tooltip: 'Mark as unread', icon: const Icon(Icons.mark_email_unread_outlined), onPressed: () => _run('unseen', sel.toList())),
              IconButton(tooltip: 'Star', icon: const Icon(Icons.star_border), onPressed: () => _run('star', sel.toList())),
              IconButton(tooltip: 'Move', icon: const Icon(Icons.drive_file_move_outline), onPressed: () => _move(sel.toList())),
              IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(sel.toList())),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'Search',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: m.search.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _search.clear();
                        m.setSearch('');
                      }),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: m.setSearch,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(spacing: 6, children: [
            FilterChip(label: const Text('Unread'), selected: m.unreadOnly, onSelected: (v) => m.setFilters(unread: v)),
            FilterChip(label: const Text('Starred'), selected: m.starredOnly, onSelected: (v) => m.setFilters(starred: v)),
            FilterChip(label: const Text('Attachments'), selected: m.attachmentsOnly, onSelected: (v) => m.setFilters(attachments: v)),
          ]),
        ),
        if (m.listLoading) const LinearProgressIndicator(minHeight: 2),
        if (m.listError.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(m.listError, style: TextStyle(color: scheme.error))),
        Expanded(child: _body(context)),
      ]),
    );
  }

  Widget _body(BuildContext context) {
    final shown = m.sections.where((s) => s.items.isNotEmpty || s.loading).toList();
    if (shown.isEmpty) {
      return Center(child: Text(m.listLoading ? '' : 'No messages'));
    }
    final rows = <Widget>[];
    for (final s in shown) {
      rows.add(InkWell(
        onTap: () => m.toggleSection(s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(children: [
            Icon(s.open ? Icons.expand_more : Icons.chevron_right, size: 18),
            const SizedBox(width: 4),
            Text('${s.title} (${s.total})', style: Theme.of(context).textTheme.labelLarge),
          ]),
        ),
      ));
      if (!s.open) continue;
      for (final msg in s.items) {
        rows.add(_Tile(
          model: m,
          msg: msg,
          selected: m.openId == msg.id,
          checked: m.selected.contains(msg.id),
          onMenu: (pos) => _menu(pos, msg),
        ));
      }
      if (s.next.isNotEmpty) {
        rows.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Center(
            child: TextButton(onPressed: s.loading ? null : () => m.loadMore(s), child: Text(s.loading ? 'Loading…' : 'Show more')),
          ),
        ));
      }
    }
    return ListView(children: rows);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.model, required this.msg, required this.selected, required this.checked, required this.onMenu});
  final AppModel model;
  final MessageSummary msg;
  final bool selected, checked;
  final void Function(Offset) onMenu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bold = msg.seen ? FontWeight.normal : FontWeight.bold;
    return GestureDetector(
      onSecondaryTapDown: (d) => onMenu(d.globalPosition),
      child: Material(
        color: selected ? scheme.secondaryContainer : (checked ? scheme.surfaceContainerHighest : Colors.transparent),
        child: InkWell(
          onTap: () => model.open(msg.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Checkbox(value: checked, onChanged: (_) => model.toggleSelected(msg.id)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(msg.sender, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold))),
                    if (msg.hasAttachments) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.attach_file, size: 14)),
                    Text(shortDate(msg.date), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                  Text(msg.subjectText, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold)),
                  if (msg.snippet.isNotEmpty)
                    Text(msg.snippet, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                  if (msg.tags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Wrap(spacing: 4, children: [
                        for (final t in msg.tags.take(4))
                          Text('#$t', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.primary)),
                      ]),
                    ),
                ]),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: msg.starred ? 'Remove star' : 'Star',
                icon: Icon(msg.starred ? Icons.star : Icons.star_border, size: 20, color: msg.starred ? Colors.amber : null),
                onPressed: () => model.act(msg.starred ? 'unstar' : 'star', ids: [msg.id]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
