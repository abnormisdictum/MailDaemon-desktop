import 'package:local_notifier/local_notifier.dart';

/// Desktop notifications from the operating system. Only used while the app
/// is running; the text comes from the server's own event stream.
class Notifier {
  bool _ready = false;
  bool _failed = false;

  Future<void> _init() async {
    if (_ready || _failed) return;
    try {
      await localNotifier.setup(appName: 'MailDaemon', shortcutPolicy: ShortcutPolicy.requireCreate);
      _ready = true;
    } catch (_) {
      _failed = true;
    }
  }

  /// Shows a notification, with a SPAM button when [onSpam] says what it
  /// does. The system draws the button, so it has the system's colour.
  Future<void> show(String title, String body, {void Function()? onSpam}) async {
    await _init();
    if (!_ready) return;
    try {
      final n = LocalNotification(title: title, body: body, actions: [if (onSpam != null) LocalNotificationAction(text: 'SPAM')]);
      if (onSpam != null) n.onClickAction = (_) => onSpam();
      await n.show();
    } catch (_) {}
  }
}
