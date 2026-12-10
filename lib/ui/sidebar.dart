import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import '../models.dart';
import 'accounts.dart';
import 'admin.dart';
import 'ai.dart';
import 'compose.dart';
import 'rules.dart';
import 'security.dart';
import 'settings.dart';
import 'util.dart';

/// The folder pane: every account with its folder tree, the tags, and the
/// actions on them (right-click or the ⋮ button), like the web interface.
class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.model});
  final AppModel model;

  AppModel get m => model;

  void _close(BuildContext context) {
    final s = Scaffold.maybeOf(context);
    if (s != null && s.isDrawerOpen) Navigator.pop(context);
  }

  void _go(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  // ---- folder operations ----

  Future<void> _newFolder(BuildContext context, MailAccount a, Mailbox? parent) async {
    final name = await askText(context, parent == null ? 'New folder in ${a.label}' : 'New folder in "${parent.label}"',
        label: 'Folder name', confirmLabel: 'Create folder', help: 'The folder is created on the mail server and kept in sync.');
    if (name == null || name.isEmpty) return;
    try {
      await m.api.createFolder(a.id, parent?.id ?? '', name);
      if (parent != null && m.isCollapsed('f:${parent.id}')) await m.toggleCollapsed('f:${parent.id}');
      await m.refreshAll();
    } on ApiException catch (e) {
      if (context.mounted) snack(context, e.message);
    }
  }

  Future<void> _rename(BuildContext context, Mailbox b) async {
    final name = await askText(context, 'Rename "${b.label}"', label: 'New name', initial: b.label, confirmLabel: 'Rename');
    if (name == null || name.isEmpty || name == b.label) return;
    try {
      await m.api.renameFolder(b.id, name);
      await m.refreshAll();
    } on ApiException catch (e) {
      if (context.mounted) snack(context, e.message);
    }
  }

  Future<void> _delete(BuildContext context, MailAccount a, Mailbox b) async {
    final subs = m.mailboxes.where((x) => x.accountId == a.id && b.delimiter.isNotEmpty && x.name.startsWith('${b.name}${b.delimiter}')).toList();
    final total = b.total + subs.fold<int>(0, (n, x) => n + x.total);
    final ok = await confirm(
      context,
      'Delete the folder "${b.label}"?',
      'Deletes it${subs.isEmpty ? '' : ' and ${subs.length} subfolder${subs.length == 1 ? '' : 's'}'} with $total message${total == 1 ? '' : 's'} on ${a.host} and in MailDaemon. This cannot be undone.',
      yes: 'Delete folder',
    );
    if (!ok) return;
    try {
      await m.api.deleteFolder(b.id);
      if (m.mailboxId == b.id || subs.any((x) => x.id == m.mailboxId)) m.pickFolder();
      await m.refreshAll();
    } on ApiException catch (e) {
      if (context.mounted) snack(context, e.message);
    }
  }

  Future<void> _markAllRead(BuildContext context, Mailbox b) async {
    final ok = await confirm(context, 'Mark ${b.unseen} message${b.unseen == 1 ? '' : 's'} in "${b.label}" as read?', 'They are marked as read here and on the mail server.', yes: 'Mark as read');
    if (!ok) return;
    final err = await m.markAllRead(b);
    if (err != null && context.mounted) snack(context, err);
  }

  void _folderMenu(BuildContext context, Offset at, MailAccount a, Mailbox b) {
    final server = a.imap && !b.local;
    final special = b.role == 'inbox' || b.local;
    showActions(context, at, [
      MenuAction('Open', Icons.folder_open_outlined, () => m.pickFolder(mailbox: b.id)),
      if (b.unseen > 0) MenuAction('Mark all as read', Icons.mark_email_read_outlined, () => _markAllRead(context, b)),
      MenuAction('Sync account now', Icons.sync, () => m.syncAccountNow(a)),
      if (server) const MenuAction.divider(),
      if (server) MenuAction('New subfolder…', Icons.create_new_folder_outlined, () => _newFolder(context, a, b)),
      if (server && !special) MenuAction('Rename…', Icons.drive_file_rename_outline, () => _rename(context, b)),
      if (server)
        MenuAction('Make a rule that moves mail here…', Icons.bolt_outlined, () {
          _go(context, RulesPage(model: m, seed: {
            'name': 'Move to ${b.label}',
            'account_id': a.id,
            'conditions': <Map<String, dynamic>>[],
            'actions': [
              {'type': 'move', 'mailbox_id': b.id}
            ],
          }));
        }),
      if (m.aiAvailable) MenuAction('Ask AI about this folder', Icons.auto_awesome_outlined, () => _go(context, AiPage(model: m, accountId: a.id, mailboxId: b.id))),
      if (server && !special) const MenuAction.divider(),
      if (server && !special) MenuAction('Delete folder…', Icons.folder_delete_outlined, () => _delete(context, a, b), danger: true),
    ]);
  }

  void _accountMenu(BuildContext context, Offset at, MailAccount a) {
    showActions(context, at, [
      MenuAction('Sync now', Icons.sync, () => m.syncAccountNow(a)),
      if (a.imap) MenuAction('New folder…', Icons.create_new_folder_outlined, () => _newFolder(context, a, null)),
      MenuAction('Show all mail of this account', Icons.all_inbox_outlined, () => m.pickFolder(account: a.id)),
      const MenuAction.divider(),
      MenuAction('Rules…', Icons.bolt_outlined, () => _go(context, RulesPage(model: m))),
      if (m.aiAvailable) MenuAction('Ask AI about this account', Icons.auto_awesome_outlined, () => _go(context, AiPage(model: m, accountId: a.id))),
      const MenuAction.divider(),
      MenuAction('Account settings…', Icons.settings_outlined, () => showAccountDialog(context, m, a)),
    ]);
  }

  // ---- drawing ----

  Widget _accountBlock(BuildContext context, MailAccount a) {
    final boxes = m.mailboxes.where((b) => b.accountId == a.id).toList();
    final collapsed = m.isCollapsed(a.id);
    final unread = boxes.fold<int>(0, (n, b) => n + b.unseen);
    final (status, bad) = a.status;
    final problem = a.lastSyncError.isNotEmpty || a.pendingError.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final rows = <Widget>[];
    if (!collapsed) {
      for (final r in folderTree(boxes, folded: (id) => m.isCollapsed('f:$id'))) {
        final b = r.box;
        rows.add(_Row(
          depth: r.depth,
          folded: r.hasKids ? m.isCollapsed('f:${b.id}') : null,
          onFold: () => m.toggleCollapsed('f:${b.id}'),
          icon: roleIcon(b.role),
          label: b.label,
          tooltip: b.local ? 'Copies of messages sent from MailDaemon' : b.path,
          count: b.unseen,
          selected: m.mailboxId == b.id,
          onTap: () {
            m.pickFolder(mailbox: b.id);
            _close(context);
          },
          onMenu: (at) => _folderMenu(context, at, a, b),
        ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GestureDetector(
        onSecondaryTapDown: (d) => _accountMenu(context, d.globalPosition, a),
        child: Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => m.toggleCollapsed(a.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 4, 4),
                child: Row(children: [
                  Icon(collapsed ? Icons.chevron_right : Icons.expand_more, size: 18),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Tooltip(
                      message: a.email,
                      child: Text(a.label.toUpperCase(), overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: .6, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (collapsed && unread > 0) Padding(padding: const EdgeInsets.only(left: 6), child: Text('$unread', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold))),
                  if (problem) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.error_outline, size: 15, color: scheme.error)),
                ]),
              ),
            ),
          ),
          _MiniButton(icon: Icons.sync, tooltip: 'Sync ${a.label} now', onTap: (_) => m.syncAccountNow(a)),
          _MiniButton(icon: Icons.more_vert, tooltip: 'Actions for ${a.label}', onTap: (at) => _accountMenu(context, at, a)),
          const SizedBox(width: 4),
        ]),
      ),
      if (!collapsed || problem)
        Padding(
          padding: const EdgeInsets.fromLTRB(30, 0, 8, 4),
          child: Text(status, style: small?.copyWith(color: bad == null ? scheme.onSurfaceVariant : (bad ? scheme.error : Colors.orange.shade700))),
        ),
      ...rows,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalUnread = m.mailboxes.fold<int>(0, (n, b) => n + b.unseen);
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.all(10),
        child: FilledButton.icon(
          onPressed: m.accounts.isEmpty ? null : () => showCompose(context, m, ComposeInit(accountId: m.accounts.first.id)),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Compose'),
        ),
      ),
      if (m.accounts.isNotEmpty)
        _Row(
          icon: Icons.all_inbox_outlined,
          label: 'All mail',
          tooltip: 'Every folder of every account',
          count: totalUnread,
          selected: m.mailboxId == null && m.tag == null && m.accountId == null,
          onTap: () {
            m.pickFolder();
            _close(context);
          },
        ),
      for (final a in m.accounts) _accountBlock(context, a),
      if (m.tags.isNotEmpty) ...[
        InkWell(
          onTap: () => m.toggleCollapsed('tags'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 12, 4),
            child: Row(children: [
              Icon(m.isCollapsed('tags') ? Icons.chevron_right : Icons.expand_more, size: 18),
              const SizedBox(width: 4),
              Text('TAGS', style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: .6, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        if (!m.isCollapsed('tags'))
          for (final t in m.tags)
            _Row(
              icon: Icons.sell_outlined,
              label: t.tag,
              tooltip: '${t.count} message${t.count == 1 ? '' : 's'} tagged "${t.tag}"',
              selected: m.tag == t.tag,
              onTap: () {
                m.pickFolder(tagName: t.tag);
                _close(context);
              },
            ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        child: TextButton.icon(
          onPressed: () => showAccountDialog(context, m, null),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add account'),
          style: TextButton.styleFrom(alignment: Alignment.centerLeft),
        ),
      ),
    ];
    Widget nav(IconData icon, String tip, VoidCallback onTap) => IconButton(tooltip: tip, icon: Icon(icon, color: scheme.onSurfaceVariant), onPressed: onTap);
    return Material(
      color: scheme.surfaceContainerLow,
      child: SafeArea(
        child: Column(children: [
          Expanded(
            child: GestureDetector(
              onSecondaryTapDown: (d) => showActions(context, d.globalPosition, [
                MenuAction('New message', Icons.edit_outlined, m.accounts.isEmpty ? null : () => showCompose(context, m, ComposeInit(accountId: m.accounts.first.id)), enabled: m.accounts.isNotEmpty),
                MenuAction('Add mail account…', Icons.add, () => showAccountDialog(context, m, null)),
                MenuAction('Rules…', Icons.bolt_outlined, () => _go(context, RulesPage(model: m)), enabled: m.accounts.isNotEmpty),
              ]),
              child: ListView(padding: EdgeInsets.zero, children: children),
            ),
          ),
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
              nav(Icons.auto_awesome_outlined, 'Ask AI', () => _go(context, AiPage(model: m))),
              nav(Icons.bolt_outlined, 'Rules', () => _go(context, RulesPage(model: m))),
              nav(Icons.shield_outlined, 'Security', () => _go(context, SecurityPage(model: m))),
              if (m.me?.isAdmin ?? false) nav(Icons.admin_panel_settings_outlined, 'Administration', () => _go(context, AdminPage(model: m))),
              nav(Icons.settings_outlined, 'Settings', () => showSettings(context, m)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final void Function(Offset) onTap;
  @override
  Widget build(BuildContext context) => Builder(
        builder: (c) => SizedBox(
          width: 26,
          height: 26,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 16,
            tooltip: tooltip,
            icon: Icon(icon),
            onPressed: () => onTap(anchorOf(c)),
          ),
        ),
      );
}

/// One row of the folder pane: a folder, "All mail" or a tag. Folders with
/// subfolders have a twisty; the ⋮ button shows when the pointer is over it.
class _Row extends StatefulWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.tooltip,
    this.count = 0,
    this.depth = 0,
    this.folded,
    this.onFold,
    this.onMenu,
  });
  final IconData icon;
  final String label;
  final String? tooltip;
  final int count, depth;
  final bool selected;
  final bool? folded; // null: no subfolders
  final VoidCallback onTap;
  final VoidCallback? onFold;
  final void Function(Offset)? onMenu;
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final w = widget;
    final bold = w.count > 0 ? FontWeight.w600 : FontWeight.normal;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapDown: w.onMenu == null ? null : (d) => w.onMenu!(d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Material(
            color: w.selected ? scheme.secondaryContainer : (_hover ? scheme.onSurface.withValues(alpha: .05) : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: w.onTap,
              child: Tooltip(
                message: w.tooltip ?? w.label,
                waitDuration: const Duration(milliseconds: 700),
                child: SizedBox(
                  height: 32,
                  child: Row(children: [
                    SizedBox(width: 2 + w.depth * 14.0),
                    SizedBox(
                      width: 22,
                      child: w.folded == null
                          ? null
                          : InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: w.onFold,
                              child: Tooltip(
                                message: w.folded! ? 'Show subfolders' : 'Hide subfolders',
                                child: Icon(w.folded! ? Icons.chevron_right : Icons.expand_more, size: 18),
                              ),
                            ),
                    ),
                    Icon(w.icon, size: 18, color: w.selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(child: Text(w.label, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: w.selected ? FontWeight.w600 : bold))),
                    if (_hover && w.onMenu != null)
                      _MiniButton(icon: Icons.more_vert, tooltip: 'Actions', onTap: w.onMenu!)
                    else if (w.count > 0)
                      Padding(padding: const EdgeInsets.only(right: 8), child: Text('${w.count}', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold))),
                    const SizedBox(width: 2),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
