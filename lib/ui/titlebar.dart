import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart';

import '../model.dart';
import '../window.dart';
import 'brand.dart';

/// The window's title bar, drawn in the app's own colours so the window and
/// the app look like one thing. It replaces the system title bar on Windows
/// and macOS (on macOS the traffic-light buttons stay, so it only leaves room
/// for them); Linux desktops keep their own decorations.
class TitleBar extends StatefulWidget {
  const TitleBar({super.key, required this.model});
  final AppModel model;
  @override
  State<TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<TitleBar> with WindowListener {
  bool _max = false;

  @override
  void initState() {
    super.initState();
    try {
      windowManager.addListener(this);
      windowManager.isMaximized().then((v) {
        if (mounted) setState(() => _max = v);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    try {
      windowManager.removeListener(this);
    } catch (_) {}
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _max = true);

  @override
  void onWindowUnmaximize() => setState(() => _max = false);

  Future<void> _toggle() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant);
    return Material(
      color: cs.surfaceContainerLow,
      child: SizedBox(
        height: 34,
        child: Row(children: [
          if (isMac) const SizedBox(width: 78),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) {
                try {
                  windowManager.startDragging();
                } catch (_) {}
              },
              onDoubleTap: _toggle,
              child: Row(children: [
                const SizedBox(width: 10),
                const BrandMark(size: 18),
                const SizedBox(width: 8),
                ListenableBuilder(
                  listenable: widget.model,
                  builder: (_, __) {
                    final n = widget.model.unreadInbox;
                    return Text(n > 0 ? 'MailDaemon ($n)' : 'MailDaemon', style: style);
                  },
                ),
              ]),
            ),
          ),
          if (!isMac) ...[
            _Caption(icon: Icons.remove, onTap: () => windowManager.minimize()),
            _Caption(icon: _max ? Icons.filter_none : Icons.crop_square, small: _max, onTap: _toggle),
            _Caption(icon: Icons.close, close: true, onTap: () => windowManager.close()),
          ],
        ]),
      ),
    );
  }
}

class _Caption extends StatefulWidget {
  const _Caption({required this.icon, required this.onTap, this.close = false, this.small = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool close;
  final bool small;
  @override
  State<_Caption> createState() => _CaptionState();
}

class _CaptionState extends State<_Caption> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = !_hover ? Colors.transparent : (widget.close ? const Color(0xFFE81123) : cs.onSurface.withValues(alpha: .08));
    final fg = _hover && widget.close ? Colors.white : cs.onSurfaceVariant;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: 46,
          height: 34,
          color: bg,
          child: Icon(widget.icon, size: widget.small ? 13 : 16, color: fg),
        ),
      ),
    );
  }
}
