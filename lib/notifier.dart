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

  Future<void> show(String title, String body) async {
    await _init();
    if (!_ready) return;
    try {
      await LocalNotification(title: title, body: body).show();
    } catch (_) {}
  }
}
