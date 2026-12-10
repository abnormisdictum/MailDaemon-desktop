import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String two(int n) => n.toString().padLeft(2, '0');

/// A short date for the list: the time today, otherwise the day.
String shortDate(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) return '${two(d.hour)}:${two(d.minute)}';
  if (d.year == now.year) return '${d.day} ${_months[d.month - 1]}';
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String longDate(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  return '${d.day} ${_months[d.month - 1]} ${d.year}, ${two(d.hour)}:${two(d.minute)}';
}

String sizeText(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

void snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'OK'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return r ?? false;
}

/// Opens an address in the system browser.
Future<void> openExternal(String url) async {
  final u = Uri.tryParse(url);
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) throw ArgumentError('Not a web address.');
  if (!await launchUrl(u, mode: LaunchMode.externalApplication)) throw StateError('The browser could not be opened.');
}

/// Opens a link in the system browser after showing where it goes.
Future<void> openLink(BuildContext context, String url) async {
  final u = Uri.tryParse(url.trim());
  if (u == null || !(u.scheme == 'http' || u.scheme == 'https' || u.scheme == 'mailto')) {
    snack(context, 'This kind of link is not opened.');
    return;
  }
  final ok = await confirm(context, 'Open this link?', u.toString(), yes: 'Open');
  if (ok) await launchUrl(u, mode: LaunchMode.externalApplication);
}

/// One entry of a context menu. A null action with no label is a divider.
class MenuAction {
  const MenuAction(this.label, this.icon, this.action, {this.danger = false, this.enabled = true, this.checked}) : divider = false;
  const MenuAction.divider()
      : label = '',
        icon = null,
        action = null,
        danger = false,
        enabled = false,
        checked = null,
        divider = true;
  final String label;
  final IconData? icon;
  final VoidCallback? action;
  final bool danger, enabled, divider;
  final bool? checked; // non-null: a check mark column instead of the icon
}

/// Shows a context menu at a screen position. The position is converted to
/// the overlay's own coordinates, so it is right below the custom title bar too.
Future<void> showActions(BuildContext context, Offset global, List<MenuAction?> entries) async {
  final items = [for (final e in entries) if (e != null) e];
  if (items.isEmpty) return;
  final box = Overlay.of(context).context.findRenderObject() as RenderBox;
  final local = box.globalToLocal(global);
  final scheme = Theme.of(context).colorScheme;
  final v = await showMenu<int>(
    context: context,
    position: RelativeRect.fromRect(Rect.fromLTWH(local.dx, local.dy, 0, 0), Offset.zero & box.size),
    items: [
      for (var i = 0; i < items.length; i++)
        if (items[i].divider)
          const PopupMenuDivider(height: 8)
        else
          PopupMenuItem<int>(
            value: i,
            enabled: items[i].enabled,
            height: 36,
            child: Row(children: [
              if (items[i].checked != null)
                SizedBox(width: 18, child: items[i].checked! ? const Icon(Icons.check, size: 18) : null)
              else
                Icon(items[i].icon, size: 18, color: items[i].danger ? scheme.error : null),
              const SizedBox(width: 12),
              Flexible(child: Text(items[i].label, style: items[i].danger ? TextStyle(color: scheme.error) : null)),
            ]),
          ),
    ],
  );
  if (v != null) items[v].action?.call();
}

/// The position of a widget on screen, for menus opened from a button.
Offset anchorOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox;
  return box.localToGlobal(Offset(0, box.size.height));
}

/// Asks for a name or other short text; null when cancelled.
Future<String?> askText(BuildContext context, String title, {String label = 'Name', String initial = '', String confirmLabel = 'OK', String? help}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()), onSubmitted: (v) => Navigator.pop(ctx, v.trim())),
          if (help != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(help, style: Theme.of(ctx).textTheme.bodySmall)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(confirmLabel)),
      ],
    ),
  );
}

IconData roleIcon(String role) => switch (role) {
      'inbox' => Icons.inbox_outlined,
      'sent' => Icons.send_outlined,
      'drafts' => Icons.drafts_outlined,
      'trash' => Icons.delete_outline,
      'junk' => Icons.report_gmailerrorred_outlined,
      'archive' => Icons.archive_outlined,
      _ => Icons.folder_outlined,
    };
