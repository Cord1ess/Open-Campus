import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores the Open Campus session token (never the UCAM password) and whose it is:
/// Keychain on iOS, Keystore on Android.
///
/// Browsers have no such place. There it goes to sessionStorage, which survives
/// a reload and isn't shared with other tabs. `web/boot.js` empties it when a closed
/// tab is reopened.
class TokenStorage {
  static const _key = 'oc_token';
  final _storage = const FlutterSecureStorage(
      webOptions: WebOptions(useSessionStorage: true));

  Future<void> save(String token, String account) => _storage.write(
      key: _key, value: jsonEncode({'token': token, 'account': account}));

  /// Null if there is none. The account is null for a token saved by an earlier
  /// version.
  Future<({String token, String? account})?> read() async {
    if (kIsWeb) {
      // Earlier versions kept it in localStorage.
      await _storage.delete(key: _key, webOptions: const WebOptions());
    }
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return (
        token: map['token'] as String,
        account: map['account'] as String?
      );
    } catch (_) {
      return (token: raw, account: null);
    }
  }

  Future<void> clear() => _storage.delete(key: _key);

  /// Earlier versions could save the UCAM password on the device.
  Future<void> deleteSavedPassword() => _storage.delete(
      key: 'oc_saved_credentials', webOptions: const WebOptions());
}
