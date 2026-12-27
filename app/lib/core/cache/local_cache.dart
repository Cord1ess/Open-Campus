import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'key_value_store.dart';

/// On-device last-view cache: the last successful payload per resource and when
/// it was fetched, so the app opens instantly and still works offline (in a browser
/// only until the page is reloaded). The server stores nothing.
///
/// Student data is kept apart from shared public data (catalog, calendar), see
/// [openStudentStore]. Every entry is stamped with the account it belongs to, which
/// is checked on every read, and all of it is wiped when the session ends.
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

  static Future<KeyValueStore> _open(bool shared) =>
      shared ? openPreferences() : openStudentStore();

  Future<void> put(String resource, Map<String, dynamic> json,
      {bool shared = false}) async {
    final account = _account;
    if (!shared && account == null) return;
    final store = await _open(shared);
    await store.write(
        _key(resource, shared),
        jsonEncode({
          if (!shared) 'owner': account,
          'fetched_at': DateTime.now().toIso8601String(),
          'data': json,
        }));
  }

  /// The stored entry, or null if there is none or it can't be read.
  Future<CachedEntry?> get(String resource, {bool shared = false}) async {
    final raw = (await _open(shared)).read(_key(resource, shared));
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

  Future<void> remove(String resource, {bool shared = false}) async =>
      (await _open(shared)).remove(_key(resource, shared));

  bool _isOwn(String raw) {
    final account = _account;
    return account != null && raw.startsWith(_stamp(account));
  }

  /// Continue as [account], as after a restart. Returns whether any of their data
  /// is stored, i.e. there is something to show before the first live fetch.
  Future<bool> resume(String account) async {
    _account = account;
    final store = await openStudentStore();
    await _removeEarlier();
    return store.keys
        .where((k) => k.startsWith(_studentPrefix))
        .any((k) => _isOwn(store.read(k) ?? ''));
  }

  /// Make [account] the owner of the student cache, first wiping anything that
  /// belongs to someone else (or to nobody known). Returns whether it was taken
  /// over from another account.
  Future<bool> claim(String account) async {
    _account = account;
    final store = await openStudentStore();
    final previous = store.read(_ownerKey);
    if (previous == account) return false;
    await _clearStudentEntries();
    await store.write(_ownerKey, account);
    return previous != null;
  }

  Future<CacheSummary> summary() async {
    var count = 0;
    var bytes = 0;
    DateTime? newest;
    for (final (shared, prefix) in _groups) {
      final store = await _open(shared);
      for (final k in store.keys.where((k) => k.startsWith(prefix))) {
        final raw = store.read(k);
        if (raw == null) continue;
        count++;
        bytes += raw.length;
        final at = _fetchedAt(raw);
        if (at != null && (newest == null || at.isAfter(newest))) newest = at;
      }
    }
    return CacheSummary(resourceCount: count, bytes: bytes, lastSynced: newest);
  }

  static const _groups = [(false, _studentPrefix), (true, _sharedPrefix)];

  /// With [keepOwner] it is still known whose app this was, so that [claim] can tell
  /// the same student coming back from another one.
  Future<void> clearStudentData({bool keepOwner = false}) {
    _account = null;
    return _clearStudentEntries(keepOwner: keepOwner);
  }

  static Future<void> _clearStudentEntries({bool keepOwner = false}) async {
    bool test(String k) => _isOfStudent(k) && !(keepOwner && k == _ownerKey);
    await _remove(await openStudentStore(), test);
    await _removeEarlier();
  }

  /// Earlier versions wrote student data to the browser's storages.
  static Future<void> _removeEarlier() async {
    if (!kIsWeb) return;
    await _remove(await openPreferences(), _isOfStudent);
    if (openTabStore() case final tab?) await _remove(tab, _isOfStudent);
  }

  static bool _isOfStudent(String k) =>
      k == _ownerKey ||
      k.startsWith(_studentPrefix) ||
      k.startsWith(_legacyPrefix);

  /// Wipe everything, public data included (Settings → Clear cached data). The
  /// owner stamp stays: the account hasn't changed.
  Future<void> clearAll() async {
    for (final (shared, prefix) in _groups) {
      await _remove(await _open(shared), (k) => k.startsWith(prefix));
    }
  }

  static Future<void> _remove(
      KeyValueStore store, bool Function(String key) test) async {
    for (final k in store.keys.where(test).toList()) {
      await store.remove(k);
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
