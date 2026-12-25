import 'package:shared_preferences/shared_preferences.dart';

export 'tab_store_stub.dart' if (dart.library.js_interop) 'tab_store_web.dart'
    show openTabStore;

import 'tab_store_stub.dart' if (dart.library.js_interop) 'tab_store_web.dart';

/// A plain store of texts on the device.
abstract interface class KeyValueStore {
  Iterable<String> get keys;
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// The app's preferences. In a browser they outlive the tab and are shared by all
/// tabs.
Future<KeyValueStore> openPreferences() async =>
    _Preferences(await SharedPreferences.getInstance());

/// Where a student's data goes: on a phone the preferences, which no other app can
/// read. In a browser it goes with the tab, as the session does, since the next
/// person at the computer uses the same browser.
Future<KeyValueStore> openStudentStore() async =>
    openTabStore() ?? await openPreferences();

class _Preferences implements KeyValueStore {
  final SharedPreferences _prefs;
  const _Preferences(this._prefs);

  @override
  Iterable<String> get keys => _prefs.getKeys();
  @override
  String? read(String key) {
    final value = _prefs.get(key);
    return value is String ? value : null;
  }

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);
  @override
  Future<void> remove(String key) => _prefs.remove(key);
}
