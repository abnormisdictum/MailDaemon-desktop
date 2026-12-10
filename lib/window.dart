import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import 'model.dart';

/// Windows and macOS draw their own title bar (see ui/titlebar.dart).
bool get isMac => Platform.isMacOS;
bool get customTitleBar => Platform.isWindows || Platform.isMacOS;

/// The native window (size, position, title, close behaviour) and the tray
/// icon. Every call is guarded: a missing tray on some Linux desktops must
/// not stop the app.
class WindowService with WindowListener, TrayListener {
  WindowService(this.model);
  final AppModel model;
  bool trayOk = false;
  Timer? _save;
  int _unread = -1;

  Future<void> init() async {
    final b = model.store.windowBounds;
    final sane = b != null && b[0] > -200 && b[1] > -200 && b[2] >= 520 && b[3] >= 420;
    try {
      await windowManager.ensureInitialized();
      final options = WindowOptions(
        size: Size(sane ? b[2] : 1280, sane ? b[3] : 820),
        minimumSize: const Size(520, 420),
        center: !sane,
        title: 'MailDaemon',
        titleBarStyle: customTitleBar ? TitleBarStyle.hidden : TitleBarStyle.normal,
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        if (sane) await windowManager.setPosition(Offset(b[0], b[1]));
        await windowManager.show();
        await windowManager.focus();
      });
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
    } catch (_) {}
    try {
      await trayManager.setIcon(Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png');
      await trayManager.setToolTip('MailDaemon');
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'show', label: 'Open MailDaemon'),
        MenuItem(key: 'check', label: 'Check for new mail'),
        MenuItem.separator(),
        MenuItem(key: 'quit', label: 'Quit'),
      ]));
      trayManager.addListener(this);
      trayOk = true;
    } catch (_) {}
    model.addListener(_update);
  }

  /// Shows the unread count in the title and the tray tooltip.
  void _update() {
    final n = model.unreadInbox;
    if (n == _unread) return;
    _unread = n;
    try {
      windowManager.setTitle(n > 0 ? 'MailDaemon ($n)' : 'MailDaemon');
      if (trayOk) trayManager.setToolTip(n > 0 ? 'MailDaemon: $n unread' : 'MailDaemon');
    } catch (_) {}
  }

  Future<void> show() async {
    try {
      await windowManager.setSkipTaskbar(false);
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }

  Future<void> quit() async {
    try {
      await _saveBounds();
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (_) {
      exit(0);
    }
  }

  Future<void> _saveBounds() async {
    try {
      if (await windowManager.isMaximized() || await windowManager.isMinimized()) return;
      final r = await windowManager.getBounds();
      await model.store.setWindowBounds([r.left, r.top, r.width, r.height]);
    } catch (_) {}
  }

  void _later() {
    _save?.cancel();
    _save = Timer(const Duration(seconds: 1), _saveBounds);
  }

  @override
  void onWindowResized() => _later();

  @override
  void onWindowMoved() => _later();

  @override
  void onWindowClose() async {
    if (model.store.closeToTray && trayOk) {
      await _saveBounds();
      try {
        await windowManager.hide();
        await windowManager.setSkipTaskbar(true);
      } catch (_) {}
    } else {
      await quit();
    }
  }

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() {
    try {
      trayManager.popUpContextMenu();
    } catch (_) {}
  }

  @override
  void onTrayMenuItemClick(MenuItem item) {
    switch (item.key) {
      case 'show':
        show();
      case 'check':
        model.syncNow().then((_) => model.refreshAll());
      case 'quit':
        quit();
    }
  }
}
