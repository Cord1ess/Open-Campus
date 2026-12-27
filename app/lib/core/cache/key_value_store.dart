import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'tab_store_stub.dart' if (dart.library.js_interop) 'tab_store_web.dart'
    show openTabStore;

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
/// read. In a browser it stays in memory, so that none of it is written to a computer
/// that others use too; even sessionStorage is a file on its disk.
Future<KeyValueStore> openStudentStore() async =>
    kIsWeb ? _memory : await openPreferences();

final _memory = MemoryStore();

class MemoryStore implements KeyValueStore {
  final _entries = <String, String>{};

  @override
  Iterable<String> get keys => _entries.keys;
  @override
  String? read(String key) => _entries[key];
  @override
  Future<void> write(String key, String value) async => _entries[key] = value;
  @override
  Future<void> remove(String key) async => _entries.remove(key);
}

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
