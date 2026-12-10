import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the app keeps on this computer: the chosen server, the preferences,
/// and the session cookie. The cookie goes into the system's secret store
/// (Keychain, Credential Manager, libsecret); where there is none it is kept
/// in memory only, so you sign in again each time the app starts.
class Store {
  Store._(this._prefs);
  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  String? _session;
  bool secureOk = true;

  static Future<Store> open() async {
    final s = Store._(await SharedPreferences.getInstance());
    try {
      s._session = await s._secure.read(key: 'session');
    } catch (_) {
      s.secureOk = false;
    }
    return s;
  }

  String get serverUrl => _prefs.getString('server') ?? '';
  Future<void> setServerUrl(String v) => _prefs.setString('server', v);

  /// Whether an http:// server (a LAN box without TLS) is allowed.
  bool get allowHttp => _prefs.getBool('allow_http') ?? false;
  Future<void> setAllowHttp(bool v) => _prefs.setBool('allow_http', v);

  String get themeMode => _prefs.getString('theme') ?? 'system';
  Future<void> setThemeMode(String v) => _prefs.setString('theme', v);

  String get accent => _prefs.getString('accent') ?? 'Blue';
  Future<void> setAccent(String v) => _prefs.setString('accent', v);

  bool get notifications => _prefs.getBool('notifications') ?? true;
  Future<void> setNotifications(bool v) => _prefs.setBool('notifications', v);

  bool get externalImages => _prefs.getBool('external_images') ?? false;
  Future<void> setExternalImages(bool v) => _prefs.setBool('external_images', v);

  double get sidebarWidth => _prefs.getDouble('sidebar_w') ?? 240;
  Future<void> setSidebarWidth(double v) => _prefs.setDouble('sidebar_w', v);
  double get listWidth => _prefs.getDouble('list_w') ?? 400;
  Future<void> setListWidth(double v) => _prefs.setDouble('list_w', v);

  /// Sidebar sections the person collapsed (account ids, "tags").
  Set<String> get collapsed => (_prefs.getStringList('collapsed') ?? const []).toSet();
  Future<void> setCollapsed(Set<String> v) => _prefs.setStringList('collapsed', v.toList());

  /// How the message list is filtered and ordered.
  String get listShow => _prefs.getString('list_show') ?? '';
  String get listSort => _prefs.getString('list_sort') ?? 'date-desc';
  bool get listGrouped => _prefs.getBool('list_grouped') ?? true;
  bool get listThreaded => _prefs.getBool('list_threaded') ?? false;
  Future<void> setListPrefs({required String show, required String sort, required bool grouped, required bool threaded}) async {
    await _prefs.setString('list_show', show);
    await _prefs.setString('list_sort', sort);
    await _prefs.setBool('list_grouped', grouped);
    await _prefs.setBool('list_threaded', threaded);
  }

  bool get closeToTray => _prefs.getBool('close_to_tray') ?? false;
  Future<void> setCloseToTray(bool v) => _prefs.setBool('close_to_tray', v);

  /// The window's last size and position: x, y, width, height.
  List<double>? get windowBounds {
    final l = _prefs.getStringList('window');
    if (l == null || l.length != 4) return null;
    final v = l.map(double.tryParse).toList();
    return v.contains(null) ? null : v.cast<double>();
  }

  Future<void> setWindowBounds(List<double> v) => _prefs.setStringList('window', v.map((e) => e.toString()).toList());

  String? get session => _session;

  Future<void> setSession(String? v) async {
    _session = v;
    if (!secureOk) return;
    try {
      if (v == null) {
        await _secure.delete(key: 'session');
      } else {
        await _secure.write(key: 'session', value: v);
      }
    } catch (_) {
      secureOk = false;
    }
  }
}
