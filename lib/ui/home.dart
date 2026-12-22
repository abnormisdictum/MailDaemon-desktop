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
import '../threads.dart';
import 'spam.dart';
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

  Future<void> _spam(List<String> ids) => markSpam(context, m, m.spamAction(ids), ids);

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

  void _menu(Offset pos, MessageSummary msg, {List<String> thread = const []}) {
    final ids = m.selected.contains(msg.id) ? m.selected.toList() : [msg.id];
    final msgs = _msgs(ids);
    final one = ids.length == 1;
    final allSeen = msgs.isNotEmpty && msgs.every((x) => x.seen);
    final allStarred = msgs.isNotEmpty && msgs.every((x) => x.starred);
    final canMove = m.accounts.any((a) => a.imap && msgs.any((x) => x.accountId == a.id));
    showActions(context, pos, [
      if (thread.length > 1 && one) ...[
        MenuAction('Mark conversation as read', Icons.mark_email_read_outlined, () => _run('seen', thread)),
        MenuAction('Mark conversation as unread', Icons.mark_email_unread_outlined, () => _run('unseen', thread)),
        MenuAction('Select conversation', Icons.checklist, () => m.toggleSelectedAll(thread)),
        MenuAction(m.spamAction(thread) == 'spam' ? 'Mark conversation as spam' : 'Conversation is not spam', spamIcon(m.spamAction(thread)), () => _spam(thread)),
        MenuAction('Delete conversation…', Icons.delete_sweep_outlined, () => _delete(thread), danger: true),
        const MenuAction.divider(),
      ],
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
      const MenuAction.divider(),
      MenuAction(spamLabel(m.spamAction(ids)), spamIcon(m.spamAction(ids)), () => _spam(ids)),
      if (one && msg.fromAddress.isNotEmpty) ...[
        MenuAction('Always spam from this sender', Icons.block, () => addSenderRule(context, m, msg.fromAddress, spam: true)),
        MenuAction('Never spam from this sender', Icons.verified_user_outlined, () => addSenderRule(context, m, msg.fromAddress, spam: false)),
      ],
      const MenuAction.divider(),
      if (one && m.aiAvailable) MenuAction('Ask AI about this message', Icons.auto_awesome_outlined, () async {
            m.open(msg.id);
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AiPage(model: m)));
          }),
      if (one) MenuAction('Download original', Icons.download_outlined, () => downloadOriginal(context, m, msg.id, msg.subject)),
      const MenuAction.divider(),
      MenuAction('Delete…', Icons.delete_outline, () => _delete(ids), danger: true),
    ]);
  }

  static const _sorts = [
    ('date-desc', 'Newest first'),
    ('date-asc', 'Oldest first'),
    ('from-asc', 'Sender A–Z'),
    ('from-desc', 'Sender Z–A'),
    ('subject-asc', 'Subject A–Z'),
    ('subject-desc', 'Subject Z–A'),
    ('size-desc', 'Largest first'),
    ('size-asc', 'Smallest first'),
  ];
  static const _shows = {'': 'All messages', 'unread': 'Unread', 'read': 'Read', 'attachments': 'With attachments'};

  final Set<String> _open = {}; // conversations shown expanded (by first message)

  Future<void> _filterDialog() async {
    var show = m.show;
    final from = TextEditingController(text: m.fromFilter);
    var since = m.since, until = m.until;
    Future<String> pick(BuildContext c, String current) async {
      final now = DateTime.now();
      final d = await showDatePicker(
        context: c,
        initialDate: DateTime.tryParse(current) ?? now,
        firstDate: DateTime(1990),
        lastDate: DateTime(now.year + 1, 12, 31),
      );
      return d == null ? current : '${d.year}-${two(d.month)}-${two(d.day)}';
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Filter messages'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              DropdownButtonFormField<String>(
                key: ValueKey(show),
                initialValue: show,
                decoration: const InputDecoration(labelText: 'Show', border: OutlineInputBorder(), isDense: true),
                items: [for (final e in _shows.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => set(() => show = v ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(controller: from, decoration: const InputDecoration(labelText: 'From', hintText: 'Name or address', border: OutlineInputBorder(), isDense: true)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(since.isEmpty ? 'Since' : 'Since $since', overflow: TextOverflow.ellipsis),
                    onPressed: () async {
                      final v = await pick(c, since);
                      set(() => since = v);
                    },
                  ),
                ),
                if (since.isNotEmpty) IconButton(tooltip: 'Clear', icon: const Icon(Icons.close, size: 16), onPressed: () => set(() => since = '')),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(until.isEmpty ? 'Until' : 'Until $until', overflow: TextOverflow.ellipsis),
                    onPressed: () async {
                      final v = await pick(c, until);
                      set(() => until = v);
                    },
                  ),
                ),
                if (until.isNotEmpty) IconButton(tooltip: 'Clear', icon: const Icon(Icons.close, size: 16), onPressed: () => set(() => until = '')),
              ]),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                m.clearFilters();
                Navigator.pop(c, false);
              },
              child: const Text('Clear'),
            ),
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Apply')),
          ],
        ),
      ),
    );
    if (ok == true) m.setView(show: show, from: from.text, since: since, until: until);
  }

  Widget _bar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = m.sections.fold<int>(0, (n, s) => n + s.items.length);
    final n = m.selected.length;
    final all = shown > 0 && n >= shown;
    Widget toggle(String tip, IconData icon, bool on, VoidCallback f) => IconButton(
          tooltip: tip,
          isSelected: on,
          icon: Icon(icon),
          style: on ? IconButton.styleFrom(backgroundColor: scheme.secondaryContainer) : null,
          onPressed: f,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 10, 2),
      child: Row(children: [
        Checkbox(
          tristate: true,
          value: n == 0 ? false : (all ? true : null),
          onChanged: shown == 0 ? null : (_) => n > 0 ? m.clearSelection() : m.selectAllVisible(),
        ),
        toggle(m.filtering ? 'Filters (active)' : 'Filter', Icons.filter_list, m.filtering, _filterDialog),
        Builder(
          builder: (c) => IconButton(
            tooltip: 'Sort: ${_sorts.firstWhere((x) => x.$1 == m.sort, orElse: () => _sorts.first).$2}',
            icon: const Icon(Icons.sort),
            onPressed: () => showActions(context, anchorOf(c), [
              for (final (v, label) in _sorts) MenuAction(label, null, () => m.setView(sort: v), checked: m.sort == v),
            ]),
          ),
        ),
        toggle(m.grouped ? 'Grouped by starred and importance: show one list' : 'One list: group by starred and importance', m.grouped ? Icons.view_agenda_outlined : Icons.format_list_bulleted, m.grouped,
            () => m.setView(grouped: !m.grouped)),
        toggle(m.threaded ? 'Conversations: show every message separately' : 'Group messages of the same conversation', Icons.forum_outlined, m.threaded, () => m.setView(threaded: !m.threaded)),
        const Spacer(),
        Text('${m.totalMatching} message${m.totalMatching == 1 ? '' : 's'}', style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  Widget _chips(BuildContext context) {
    Widget chip(String label, VoidCallback clear) => InputChip(label: Text(label), visualDensity: VisualDensity.compact, onDeleted: clear);
    final chips = <Widget>[
      if (m.tag != null) chip('Tag: ${m.tag}', () => m.pickFolder(mailbox: m.mailboxId)),
      if (m.mailboxId == null && m.accountId != null) chip('Account: ${m.title.replaceFirst('All mail · ', '')}', () => m.pickFolder()),
      if (m.show.isNotEmpty) chip(_shows[m.show] ?? m.show, () => m.setView(show: '')),
      if (m.fromFilter.isNotEmpty) chip('From: ${m.fromFilter}', () => m.setView(from: '')),
      if (m.since.isNotEmpty) chip('Since ${m.since}', () => m.setView(since: '')),
      if (m.until.isNotEmpty) chip('Until ${m.until}', () => m.setView(until: '')),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 4), child: Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 6, runSpacing: 2, children: chips)));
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
              SpamButton(type: m.spamAction(sel), onPressed: () => _spam(sel.toList())),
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
          ]),
        ),
        _bar(context),
        _chips(context),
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
      if (m.grouped) {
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
      }
      if (m.threaded) {
        for (final t in buildThreads(s.items)) {
          final multi = t.count > 1;
          final key = t.head.id;
          final open = multi && _open.contains(key);
          rows.add(_Tile(
            model: m,
            msg: t.head,
            selected: m.openId != null && t.ids.contains(m.openId),
            checked: t.ids.every(m.selected.contains),
            onCheck: () => m.toggleSelectedAll(t.ids),
            onMenu: (pos) => _menu(pos, t.head, thread: t.ids),
            onSpam: () => _spam(t.ids),
            count: t.count,
            unread: t.unread,
            expanded: open,
            onToggle: multi ? () => setState(() => open ? _open.remove(key) : _open.add(key)) : null,
          ));
          if (open) {
            for (final msg in t.messages.skip(1)) {
              rows.add(_Tile(
                model: m,
                msg: msg,
                selected: m.openId == msg.id,
                checked: m.selected.contains(msg.id),
                onCheck: () => m.toggleSelected(msg.id),
                onMenu: (pos) => _menu(pos, msg),
                onSpam: () => _spam([msg.id]),
                indent: true,
              ));
            }
          }
        }
      } else {
        for (final msg in s.items) {
          rows.add(_Tile(
            model: m,
            msg: msg,
            selected: m.openId == msg.id,
            checked: m.selected.contains(msg.id),
            onCheck: () => m.toggleSelected(msg.id),
            onMenu: (pos) => _menu(pos, msg),
            onSpam: () => _spam([msg.id]),
          ));
        }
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
  const _Tile({
    required this.model,
    required this.msg,
    required this.selected,
    required this.checked,
    required this.onCheck,
    required this.onMenu,
    required this.onSpam,
    this.count = 1,
    this.unread,
    this.expanded = false,
    this.onToggle,
    this.indent = false,
  });
  final AppModel model;
  final MessageSummary msg;
  final bool selected, checked, expanded, indent;
  final bool? unread; // for a conversation: any message unread
  final int count;
  final VoidCallback onCheck, onSpam;
  final VoidCallback? onToggle;
  final void Function(Offset) onMenu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUnread = unread ?? !msg.seen;
    final bold = isUnread ? FontWeight.bold : FontWeight.normal;
    return GestureDetector(
      onSecondaryTapDown: (d) => onMenu(d.globalPosition),
      child: Material(
        color: selected ? scheme.secondaryContainer : (checked ? scheme.surfaceContainerHighest : Colors.transparent),
        child: InkWell(
          onTap: () => model.open(msg.id),
          child: Padding(
            padding: EdgeInsets.fromLTRB(indent ? 30 : 4, 4, 10, 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Checkbox(value: checked, onChanged: (_) => onCheck()),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(msg.sender, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold))),
                    if (onToggle != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: onToggle,
                          child: Tooltip(
                            message: expanded ? 'Hide the other messages of this conversation' : 'Show the $count messages of this conversation',
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(7, 1, 3, 1),
                              decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text('$count', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold)),
                                Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 14),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    if (msg.importance != 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(msg.importance > 0 ? Icons.keyboard_double_arrow_up : Icons.keyboard_double_arrow_down, size: 15, color: msg.importance > 0 ? scheme.error : scheme.outline),
                      ),
                    if (msg.hasAttachments) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.attach_file, size: 14)),
                    Text(shortDate(msg.date), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                  Row(children: [
                    if (msg.spam)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(6)),
                        child: Text('Spam', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onErrorContainer)),
                      ),
                    Expanded(child: Text(msg.subjectText, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold))),
                  ]),
                  if (msg.snippet.isNotEmpty)
                    Text(msg.snippet, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                  if (msg.tags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Wrap(spacing: 4, children: [
                        for (final t in msg.tags.take(4)) Text('#$t', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.primary)),
                      ]),
                    ),
                ]),
              ),
              Column(children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: msg.starred ? 'Remove star' : 'Star',
                  icon: Icon(msg.starred ? Icons.star : Icons.star_border, size: 20, color: msg.starred ? Colors.amber : null),
                  onPressed: () => model.act(msg.starred ? 'unstar' : 'star', ids: [msg.id]),
                ),
                SpamButton(type: model.spamAction([msg.id]), size: 20, compact: true, onPressed: onSpam),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
