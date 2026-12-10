import 'package:flutter/material.dart';

import '../model.dart';
import '../theme.dart';

Future<void> showSettings(BuildContext context, AppModel model) {
  return showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: ListenableBuilder(listenable: model, builder: (c, _) => _Settings(model: model)),
      ),
    ),
  );
}

class _Settings extends StatelessWidget {
  const _Settings({required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final m = model;
    return ListView(padding: const EdgeInsets.all(20), shrinkWrap: true, children: [
      Row(children: [
        Text('Settings', style: Theme.of(context).textTheme.titleLarge),
        const Spacer(),
        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
      ]),
      const SizedBox(height: 8),
      Text('Theme', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'system', label: Text('System')),
          ButtonSegment(value: 'light', label: Text('Light')),
          ButtonSegment(value: 'dark', label: Text('Dark')),
        ],
        selected: {m.themeMode},
        onSelectionChanged: (s) => m.setTheme(s.first),
      ),
      const SizedBox(height: 16),
      Text('Accent colour', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in accents)
          Tooltip(
            message: a.name,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => m.setAccent(a.name),
              child: CircleAvatar(
                radius: 14,
                backgroundColor: a.color,
                child: m.accent == a.name ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
              ),
            ),
          ),
      ]),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Desktop notifications'),
        subtitle: const Text('Shown while the app is running, when new mail arrives.'),
        value: m.store.notifications,
        onChanged: m.setNotifications,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Keep running in the tray when the window is closed'),
        subtitle: const Text('So notifications keep coming. Quit from the tray icon.'),
        value: m.store.closeToTray,
        onChanged: m.setCloseToTray,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Always load images in messages'),
        subtitle: const Text('Images from other sites are loaded through your server, which hides your address. Trackers stay blocked.'),
        value: m.store.externalImages,
        onChanged: m.setExternalImages,
      ),
      const Divider(),
      ListTile(contentPadding: EdgeInsets.zero, title: const Text('Server'), subtitle: Text(m.store.serverUrl)),
      if (!m.store.secureOk)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('No system keyring was found, so your sign-in is kept in memory only and you will sign in again each time the app starts.'),
        ),
      Row(children: [
        OutlinedButton(
          onPressed: () async {
            Navigator.pop(context);
            await m.signOut();
          },
          child: const Text('Sign out'),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () async {
            Navigator.pop(context);
            await m.signOut();
            await m.changeServer();
          },
          child: const Text('Use a different server'),
        ),
      ]),
      const SizedBox(height: 8),
      Text('MailDaemon desktop 0.1.0', style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}
