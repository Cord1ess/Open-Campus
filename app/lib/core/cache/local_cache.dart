import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// On-device last-view cache: the last successful payload per resource and when
/// it was fetched, so the app opens instantly and still works offline. The
/// server stores nothing.
///
/// Student data is kept apart from shared public data (catalog, calendar): every
/// entry is stamped with the account it belongs to, and all of it is wiped on
/// logout. The stamp is checked on every read, because browser tabs share this
/// storage while each can be signed in as someone else.
class LocalCache {
  // The version is part of the prefix: bump it when the stored shape changes, and
  // list the old prefix as legacy so its entries are cleaned up.
  static const _studentPrefix = 'oc_v2_student_';
  static const _sharedPrefix = 'oc_v2_shared_';
  static const _legacyPrefix = 'oc_cache_';
  static const _ownerKey = 'oc_v2_owner';

  /// Whose data this app (or browser tab) reads and writes. Null = nobody's.
  String? _account;

  /// How the stored entries of [account] start.
  static String _stamp(String account) => '{"owner":${jsonEncode(account)},';

  static String _key(String resource, bool shared) =>
      '${shared ? _sharedPrefix : _studentPrefix}$resource';

  Future<void> put(String resource, Map<String, dynamic> json,
      {bool shared = false}) async {
    final account = _account;
    if (!shared && account == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key(resource, shared),
        jsonEncode({
          if (!shared) 'owner': account,
          'fetched_at': DateTime.now().toIso8601String(),
          'data': json,
        }));
  }

  /// The stored entry, or null if there is none or it can't be read.
  Future<CachedEntry?> get(String resource, {bool shared = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(resource, shared));
    if (raw == null || !(shared || _isOwn(raw))) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return CachedEntry(
        fetchedAt: DateTime.parse(m['fetched_at'] as String),
        data: m['data'] as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> remove(String resource, {bool shared = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(resource, shared));
  }

  bool _isOwn(String raw) {
    final account = _account;
    return account != null && raw.startsWith(_stamp(account));
  }

  /// Continue as [account], as after a restart. Returns whether any of their data
  /// is stored, i.e. there is something to show before the first live fetch.
  Future<bool> resume(String account) async {
    _account = account;
    final prefs = await SharedPreferences.getInstance();
    return prefs
        .getKeys()
        .where((k) => k.startsWith(_studentPrefix))
        .any((k) => _isOwn(prefs.getString(k) ?? ''));
  }

  /// Make [account] the owner of the student cache, first wiping anything that
  /// belongs to someone else (or to nobody known). Returns whether it was taken
  /// over from another account.
  Future<bool> claim(String account) async {
    _account = account;
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getString(_ownerKey);
    if (previous == account) return false;
    await _clearStudentEntries();
    await prefs.setString(_ownerKey, account);
    return previous != null;
  }

  Future<CacheSummary> summary() async {
    final prefs = await SharedPreferences.getInstance();
    var count = 0;
    var bytes = 0;
    DateTime? newest;
    for (final k in prefs.getKeys().where(_isEntry)) {
      final raw = prefs.getString(k);
      if (raw == null) continue;
      count++;
      bytes += raw.length;
      final at = _fetchedAt(raw);
      if (at != null && (newest == null || at.isAfter(newest))) newest = at;
    }
    return CacheSummary(resourceCount: count, bytes: bytes, lastSynced: newest);
  }

  Future<void> clearStudentData() {
    _account = null;
    return _clearStudentEntries();
  }

  static Future<void> _clearStudentEntries() => _clear((k) =>
      k == _ownerKey ||
      k.startsWith(_studentPrefix) ||
      k.startsWith(_legacyPrefix));

  /// Wipe everything, public data included (Settings → Clear cached data). The
  /// owner stamp stays: the account hasn't changed.
  Future<void> clearAll() => _clear(_isEntry);

  static bool _isEntry(String k) =>
      k.startsWith(_studentPrefix) || k.startsWith(_sharedPrefix);

  static Future<void> _clear(bool Function(String key) test) async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where(test).toList()) {
      await prefs.remove(k);
    }
  }

  static final _fetchedAtField = RegExp(r'"fetched_at":"([^"]+)"');

  /// Reads the timestamp without decoding the whole (possibly large) payload.
  static DateTime? _fetchedAt(String raw) {
    final m = _fetchedAtField
        .firstMatch(raw.length > 200 ? raw.substring(0, 200) : raw);
    return m == null ? null : DateTime.tryParse(m.group(1)!);
  }
}

/// What the on-device cache currently holds, for the Settings disclosure.
class CacheSummary {
  final int resourceCount;
  final int bytes;
  final DateTime? lastSynced;
  const CacheSummary({
    required this.resourceCount,
    required this.bytes,
    required this.lastSynced,
  });

  bool get isEmpty => resourceCount == 0;
}

class CachedEntry {
  final DateTime fetchedAt;
  final Map<String, dynamic> data;
  const CachedEntry({required this.fetchedAt, required this.data});
}
