import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model.dart';
import '../models.dart';
import 'admin.dart';
import 'ai.dart';
import 'compose.dart';
import 'reader.dart';
import 'rules.dart';
import 'security.dart';
import 'settings.dart';
import 'util.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.model});
  final AppModel model;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late double _sw = widget.model.store.sidebarWidth;
  late double _lw = widget.model.store.listWidth;

  AppModel get m => widget.model;

  Widget _grip(void Function(double dx) onDrag, VoidCallback onEnd) => MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) => setState(() => onDrag(d.delta.dx)),
          onHorizontalDragEnd: (_) => onEnd(),
          child: SizedBox(
            width: 7,
            child: Center(child: Container(width: 1, color: Theme.of(context).dividerColor)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        for (final mod in [LogicalKeyboardKey.control, LogicalKeyboardKey.meta]) ...{
          SingleActivator(LogicalKeyboardKey.keyN, control: mod == LogicalKeyboardKey.control, meta: mod == LogicalKeyboardKey.meta): () =>
              showCompose(context, m, ComposeInit(accountId: m.accounts.isNotEmpty ? m.accounts.first.id : '')),
          SingleActivator(LogicalKeyboardKey.keyF, control: mod == LogicalKeyboardKey.control, meta: mod == LogicalKeyboardKey.meta): () =>
              m.searchFocus.requestFocus(),
          SingleActivator(LogicalKeyboardKey.keyR, control: mod == LogicalKeyboardKey.control, meta: mod == LogicalKeyboardKey.meta): () =>
              m.syncNow().then((_) => m.refreshAll()),
        },
        const SingleActivator(LogicalKeyboardKey.f5): () => m.refreshAll(),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (m.selected.isNotEmpty) {
            m.clearSelection();
          } else if (m.openId != null) {
            m.closeMessage();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: m,
          builder: (context, _) => LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 1000;
            final medium = c.maxWidth >= 700;
            final sidebar = Sidebar(model: m);
            final list = ListPane(model: m);
            final reader = ReaderPane(model: m);
            if (wide) {
              // The list may take at most half of what the sidebar leaves.
              final sw = _sw.clamp(180.0, 360.0);
              final lw = _lw.clamp(280.0, (c.maxWidth - sw - 360).clamp(280.0, 900.0));
              return Scaffold(
                body: Row(children: [
                  SizedBox(width: sw, child: sidebar),
                  _grip((dx) => _sw = (_sw + dx).clamp(180.0, 360.0), () => m.store.setSidebarWidth(_sw)),
                  SizedBox(width: lw, child: list),
                  _grip((dx) => _lw = (_lw + dx).clamp(280.0, 900.0), () => m.store.setListWidth(_lw)),
                  Expanded(child: reader),
                ]),
              );
            }
            if (medium) {
              final lw = _lw.clamp(280.0, (c.maxWidth - 300).clamp(280.0, 700.0));
              return Scaffold(
                drawer: Drawer(child: sidebar),
                body: Row(children: [
                  SizedBox(width: lw, child: list),
                  _grip((dx) => _lw = (_lw + dx).clamp(280.0, 900.0), () => m.store.setListWidth(_lw)),
                  Expanded(child: reader),
                ]),
              );
            }
            return Scaffold(
              drawer: Drawer(child: sidebar),
              body: m.openId != null ? reader : list,
            );
          }),
        ),
      ),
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

  Widget _header(BuildContext context, String key, String label, {int count = 0}) {
    final closed = model.isCollapsed(key);
    return InkWell(
      onTap: () => model.toggleCollapsed(key),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 4),
        child: Row(children: [
          Icon(closed ? Icons.chevron_right : Icons.expand_more, size: 18),
          const SizedBox(width: 2),
          Expanded(
            child: Text(label.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 0.6, fontWeight: FontWeight.w700)),
          ),
          if (closed && count > 0) Text('$count', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = model;
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.all(10),
        child: FilledButton.icon(
          onPressed: () => showCompose(context, m, ComposeInit(accountId: m.accounts.isNotEmpty ? m.accounts.first.id : '')),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Compose'),
        ),
      ),
      _item(context, icon: Icons.all_inbox_outlined, label: 'All mail', selected: m.mailboxId == null && m.tag == null, onTap: () => m.pickFolder()),
    ];
    for (final a in m.accounts) {
      final boxes = m.mailboxes.where((b) => b.accountId == a.id).toList();
      final unread = boxes.fold<int>(0, (x, b) => x + (b.role == 'inbox' ? b.unseen : 0));
      children.add(_header(context, a.id, a.label, count: unread));
      if (m.isCollapsed(a.id)) continue;
      for (final b in boxes) {
        children.add(_item(context,
            icon: _icon(b.role), label: b.label, count: b.unseen, selected: m.mailboxId == b.id, onTap: () => m.pickFolder(mailbox: b.id)));
      }
    }
    if (m.tags.isNotEmpty) {
      children.add(_header(context, 'tags', 'Tags'));
      if (!m.isCollapsed('tags')) {
        for (final t in m.tags) {
          children.add(_item(context, icon: Icons.sell_outlined, label: t.tag, count: t.count, selected: m.tag == t.tag, onTap: () => m.pickFolder(tagName: t.tag)));
        }
      }
    }
    void go(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    Widget nav(IconData icon, String tip, VoidCallback onTap) => IconButton(tooltip: tip, icon: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant), onPressed: onTap);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SafeArea(
        child: Column(children: [
          Expanded(child: ListView(padding: EdgeInsets.zero, children: children)),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
            child: Row(children: [
              Icon(Icons.circle, size: 9, color: m.live ? Colors.green : Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: m.live ? 'Live updates on' : 'Reconnecting…',
                  child: Text(m.me?.user.email ?? '', overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              nav(Icons.auto_awesome_outlined, 'Ask AI', () => go(AiPage(model: m))),
              nav(Icons.rule_folder_outlined, 'Rules', () => go(RulesPage(model: m))),
              nav(Icons.shield_outlined, 'Security', () => go(SecurityPage(model: m))),
              if (m.me?.isAdmin ?? false) nav(Icons.admin_panel_settings_outlined, 'Administration', () => go(AdminPage(model: m))),
              nav(Icons.settings_outlined, 'Settings', () => showSettings(context, m)),
            ]),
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
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                focusNode: m.searchFocus,
                decoration: InputDecoration(
                  hintText: 'Search mail',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: m.search.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 16),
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
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Unread only',
              isSelected: m.unreadOnly,
              icon: const Icon(Icons.mark_email_unread_outlined),
              selectedIcon: const Icon(Icons.mark_email_unread),
              onPressed: () => m.setFilters(unread: !m.unreadOnly),
            ),
            IconButton(
              tooltip: 'Starred only',
              isSelected: m.starredOnly,
              icon: const Icon(Icons.star_border),
              selectedIcon: const Icon(Icons.star),
              onPressed: () => m.setFilters(starred: !m.starredOnly),
            ),
            IconButton(
              tooltip: 'With attachments',
              isSelected: m.attachmentsOnly,
              icon: const Icon(Icons.attach_file),
              onPressed: () => m.setFilters(attachments: !m.attachmentsOnly),
            ),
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
