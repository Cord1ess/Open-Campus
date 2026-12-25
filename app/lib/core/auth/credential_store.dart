import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Remembers the user's UCAM login on this device, if they opted in, so they
/// don't have to retype it. It is only ever sent to log in, and is gone after
/// [lifetime], counted from when it was last typed.
class CredentialStore {
  CredentialStore({this.enabled = true});

  /// When false nothing is saved, and anything saved earlier is deleted on the
  /// next [read].
  final bool enabled;

  static const lifetime = Duration(days: 30);
  static const _key = 'oc_saved_credentials';
  final _storage = const FlutterSecureStorage();

  Future<void> save(String studentId, String password) async {
    if (!enabled) return;
    await _storage.write(
        key: _key,
        value: jsonEncode({
          'id': studentId,
          'pw': password,
          'exp': DateTime.now().add(lifetime).millisecondsSinceEpoch,
        }));
  }

  /// The saved login, or null if there is none, it has expired or it can't be
  /// read.
  Future<({String id, String password})?> read() async {
    try {
      if (!enabled) {
        await clear();
        return null;
      }
      final blob = await _storage.read(key: _key);
      if (blob == null || blob.isEmpty) return null;
      final map = jsonDecode(blob) as Map<String, dynamic>;
      final expiry = map['exp'] as int?;
      if (expiry == null || DateTime.now().millisecondsSinceEpoch > expiry) {
        await clear();
        return null;
      }
      return (id: map['id'] as String, password: map['pw'] as String);
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() => _storage.delete(key: _key);
}
