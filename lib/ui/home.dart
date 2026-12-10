import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../model.dart';
import '../models.dart';
import 'actions.dart';
import 'ai.dart';
import 'compose.dart';
import 'reader.dart';
import 'sidebar.dart';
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

class ListPane extends StatefulWidget {
  const ListPane({super.key, required this.model});
  final AppModel model;
  @override
  State<ListPane> createState() => _ListPaneState();
}

class _ListPaneState extends State<ListPane> {
  final _search = TextEditingController();

  AppModel get m => widget.model;

  List<MessageSummary> _msgs(List<String> ids) => m.sections.expand((s) => s.items).where((x) => ids.contains(x.id)).toList();

  Future<void> _delete(List<String> ids) => deleteMessages(context, m, ids);

  Future<void> _move(List<String> ids) {
    final msgs = _msgs(ids);
    return moveMessages(context, m, ids,
        accountIds: {for (final x in msgs) x.accountId}, currentMailbox: msgs.length == 1 ? msgs.first.mailboxId : null);
  }

  Future<void> _run(String type, List<String> ids) async {
    final err = await m.act(type, ids: ids);
    if (err != null && mounted) snack(context, err);
  }

  Future<void> _reply(MessageSummary msg, {required bool all}) async {
    try {
      final d = await m.api.message(msg.id);
      if (mounted) showCompose(context, m, ComposeInit.reply(d, m, all: all));
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  Future<void> _forward(MessageSummary msg) async {
    try {
      final d = await m.api.message(msg.id);
      if (mounted) showCompose(context, m, ComposeInit.forward(d));
    } on ApiException catch (e) {
      if (mounted) snack(context, e.message);
    }
  }

  void _menu(Offset pos, MessageSummary msg) {
    final ids = m.selected.contains(msg.id) ? m.selected.toList() : [msg.id];
    final msgs = _msgs(ids);
    final one = ids.length == 1;
    final allSeen = msgs.isNotEmpty && msgs.every((x) => x.seen);
    final allStarred = msgs.isNotEmpty && msgs.every((x) => x.starred);
    final canMove = m.accounts.any((a) => a.imap && msgs.any((x) => x.accountId == a.id));
    showActions(context, pos, [
      if (one) MenuAction('Open', Icons.drafts_outlined, () => m.open(msg.id)),
      if (one) MenuAction('Reply', Icons.reply, () => _reply(msg, all: false)),
      if (one) MenuAction('Reply all', Icons.reply_all, () => _reply(msg, all: true)),
      if (one) MenuAction('Forward', Icons.forward, () => _forward(msg)),
      if (one) const MenuAction.divider(),
      if (!allSeen) MenuAction('Mark as read', Icons.mark_email_read_outlined, () => _run('seen', ids)),
      if (allSeen || !one) MenuAction('Mark as unread', Icons.mark_email_unread_outlined, () => _run('unseen', ids)),
      if (!allStarred) MenuAction('Star', Icons.star_border, () => _run('star', ids)),
      if (allStarred || msgs.any((x) => x.starred)) MenuAction('Remove star', Icons.star_outline, () => _run('unstar', ids)),
      MenuAction('Importance…', Icons.keyboard_double_arrow_up, () => setImportance(context, m, ids, current: one ? msg.importance : null)),
      MenuAction('Tags…', Icons.sell_outlined, () => editTags(context, m, ids, current: one ? msg.tags : const [])),
      if (canMove) MenuAction('Move to…', Icons.drive_file_move_outline, () => _move(ids)),
      if (one && m.aiAvailable) MenuAction('Ask AI about this message', Icons.auto_awesome_outlined, () async {
            m.open(msg.id);
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AiPage(model: m)));
          }),
      if (one) MenuAction('Download original', Icons.download_outlined, () => downloadOriginal(context, m, msg.id, msg.subject)),
      const MenuAction.divider(),
      MenuAction('Delete…', Icons.delete_outline, () => _delete(ids), danger: true),
    ]);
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
              IconButton(tooltip: 'Importance', icon: const Icon(Icons.keyboard_double_arrow_up), onPressed: () => setImportance(context, m, sel.toList())),
              IconButton(tooltip: 'Tags', icon: const Icon(Icons.sell_outlined), onPressed: () => editTags(context, m, sel.toList())),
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
                    if (msg.importance != 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(msg.importance > 0 ? Icons.keyboard_double_arrow_up : Icons.keyboard_double_arrow_down, size: 15, color: msg.importance > 0 ? scheme.error : scheme.outline),
                      ),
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
