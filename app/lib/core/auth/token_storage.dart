import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores the Open Campus session token (never the UCAM password): Keychain on
/// iOS, Keystore on Android.
///
/// Browsers have no such place. There it goes to sessionStorage, which survives
/// a reload but not closing the tab, and isn't shared with other sites' tabs on
/// the same origin.
class TokenStorage {
  static const _key = 'oc_token';
  final _storage = const FlutterSecureStorage(
      webOptions: WebOptions(useSessionStorage: true));

  Future<void> save(String token) => _storage.write(key: _key, value: token);

  Future<String?> read() async {
    if (kIsWeb) {
      // Earlier versions kept it in localStorage.
      await _storage.delete(key: _key, webOptions: const WebOptions());
    }
    return _storage.read(key: _key);
  }

  Future<void> clear() => _storage.delete(key: _key);
}
