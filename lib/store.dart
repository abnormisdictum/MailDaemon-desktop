import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the app keeps on this computer: the chosen server, the preferences,
/// and the session cookie. The cookie goes into the system's secret store
/// (Keychain, Credential Manager, libsecret); where there is none it is kept
/// in memory only, so you sign in again each time the app starts.
class Store {
  Store._(this._prefs);
  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    mOptions: MacOsOptions(useDataProtectionKeyChain: false),
  );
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
