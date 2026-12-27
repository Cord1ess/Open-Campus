import 'package:web/web.dart' as web;

import 'key_value_store.dart';

KeyValueStore? openTabStore() => const _TabStore();

/// The browser's sessionStorage: survives a reload, and no other tab can read it.
/// `web/boot.js` empties it when a closed tab is reopened.
class _TabStore implements KeyValueStore {
  const _TabStore();

  static web.Storage get _storage => web.window.sessionStorage;

  @override
  Iterable<String> get keys => [
        for (var i = 0; i < _storage.length; i++)
          if (_storage.key(i) case final key?) key,
      ];
  @override
  String? read(String key) => _storage.getItem(key);
  @override
  Future<void> write(String key, String value) async =>
      _storage.setItem(key, value);
  @override
  Future<void> remove(String key) async => _storage.removeItem(key);
}
