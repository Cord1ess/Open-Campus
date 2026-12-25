import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/cache/key_value_store.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/notifications/web_notify.dart';
import '../dashboard/dashboard_controller.dart';
import 'calendar_model.dart';

/// What really happened when a reminder was switched on.
enum ReminderResult {
  /// A notification is scheduled for 9 AM on the day.
  scheduled,

  /// Web: tracked in the app only; browsers can't fire it on the day.
  trackedOnly,

  /// The user (or the system) doesn't allow notifications. Nothing was set.
  permissionDenied,

  /// 9 AM on the event's first day has already passed. Nothing was set.
  tooLate,

  /// The system refused. Nothing was set.
  failed,
}

/// Ids of the calendar events the user wants to be reminded of.
final calendarRemindersProvider =
    StateNotifierProvider<CalendarReminders, Set<String>>((ref) {
  final reminders = CalendarReminders();
  ref.listen(academicCalendarProvider, (_, next) {
    final data = next.dataOrNull;
    if (data != null) reminders.reconcile(data).ignore();
  }, fireImmediately: true);
  return reminders;
});

class CalendarReminders extends StateNotifier<Set<String>> {
  CalendarReminders({NotificationService? notifications})
      : _notifications = notifications ?? NotificationService.instance,
        super(const {}) {
    _run(() async => _update(await _stored())).ignore();
  }

  static const _key = 'oc_calendar_reminders';
  static const _stableIdsKey = 'oc_reminders_stable_ids';

  final NotificationService _notifications;

  /// Operations run one after another, so a toggle can't interleave with a
  /// calendar update.
  Future<void> _queue = Future.value();

  Future<T> _run<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// In a browser they go with the tab, like all of the student's data; a phone
  /// needs them for as long as the notifications are scheduled.
  final KeyValueStore? _tab = openTabStore();

  Future<Set<String>> _stored() async {
    if (_tab case final tab?) {
      final text = tab.read(_key);
      return text == null ? {} : {...(jsonDecode(text) as List).cast<String>()};
    }
    final prefs = await SharedPreferences.getInstance();
    return {...?prefs.getStringList(_key)};
  }

  void _update(Set<String> ids) {
    if (mounted && !setEquals(state, ids)) state = ids;
  }

  Future<void> _save(Set<String> ids) async {
    if (_tab case final tab?) {
      await tab.write(_key, jsonEncode(ids.toList()));
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, ids.toList());
    }
    _update(ids);
  }

  Future<ReminderResult> enable(CalendarEvent event) => _run(() async {
        final result = await _activate(event);
        if (result == ReminderResult.scheduled ||
            result == ReminderResult.trackedOnly) {
          final stored = await _stored();
          if (stored.isEmpty) await _markMigrated();
          await _save({...stored, event.id});
        }
        return result;
      });

  Future<ReminderResult> _activate(CalendarEvent event) async {
    if (kIsWeb) {
      final shown = await showWebConfirmation(
          'Reminder set: ${event.title}', _body(event));
      return shown
          ? ReminderResult.trackedOnly
          : ReminderResult.permissionDenied;
    }
    try {
      if (!await _notifications.requestPermission()) {
        return ReminderResult.permissionDenied;
      }
      return await _schedule(event)
          ? ReminderResult.scheduled
          : ReminderResult.tooLate;
    } catch (_) {
      return ReminderResult.failed;
    }
  }

  Future<void> disable(CalendarEvent event) => _run(() async {
        await _save((await _stored())..remove(event.id));
        await _cancel(event.id);
      });

  /// Earlier versions kept them for the whole browser, whoever used it next.
  static Future<void> forgetShared() async {
    if (kIsWeb) await (await SharedPreferences.getInstance()).remove(_key);
  }

  /// Drop every reminder (logout).
  Future<void> clear() => _run(() async {
        if ((await _stored()).isEmpty) return;
        await _save(const {});
        try {
          await _notifications.cancelAll();
        } catch (_) {/* nothing scheduled that we could still reach */}
      });

  /// Bring the reminders in line with a freshly loaded calendar. Event ids
  /// contain the date, so when the university moves an event its reminder has to
  /// move along; reminders of withdrawn events are dropped.
  Future<void> reconcile(AcademicCalendarData data) => _run(() async {
        final stored = await _stored();
        if (stored.isEmpty) return;

        final byId = <String, CalendarEvent>{};
        // Null when several events share a title: no way to tell which one it was.
        final byTitle = <String, CalendarEvent?>{};
        final calendars = <String>{};
        for (final e in data.calendars.expand((c) => c.events)) {
          byId[e.id] = e;
          byTitle.update(_titleKey(e.id), (_) => null, ifAbsent: () => e);
          calendars.add(_calendarKey(e.id));
        }

        final keep = <String>{};
        final moved = <CalendarEvent>[];
        for (final id in stored) {
          final successor = byTitle[_titleKey(id)];
          if (byId.containsKey(id) || !calendars.contains(_calendarKey(id))) {
            keep.add(id);
          } else {
            await _cancel(id);
            if (successor != null) {
              keep.add(successor.id);
              moved.add(successor);
            }
          }
        }

        // Older versions scheduled under ids that can change between builds and
        // so can't be cancelled one by one: start over once.
        final prefs = await SharedPreferences.getInstance();
        final migrate = !kIsWeb && prefs.getBool(_stableIdsKey) != true;
        try {
          if (migrate) await _notifications.cancelAll();
          for (final e in migrate ? keep.map((id) => byId[id]) : moved) {
            if (e != null && !kIsWeb) await _schedule(e);
          }
          if (migrate) await _markMigrated();
        } catch (_) {/* tried again with the next calendar load */}
        if (!setEquals(keep, stored)) await _save(keep);
      });

  Future<void> _markMigrated() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_stableIdsKey, true);
  }

  Future<bool> _schedule(CalendarEvent e) => _notifications.scheduleAt(
        id: e.notificationId,
        title: e.title,
        body: _body(e),
        when: DateTime(e.date.year, e.date.month, e.date.day, 9),
      );

  Future<void> _cancel(String id) async {
    try {
      await _notifications.cancel(stableNotificationId(id));
    } catch (_) {/* best effort */}
  }

  static String _body(CalendarEvent e) => [
        if (e.dateText.isNotEmpty) e.dateText,
        if (e.detail != null && e.detail!.isNotEmpty) e.detail!,
      ].join(' · ');

  // An id is "term|program|start|end|day|title"; the title may contain "|".
  static String _calendarKey(String id) => id.split('|').take(2).join('|');
  static String _titleKey(String id) =>
      '${_calendarKey(id)}|${id.split('|').skip(5).join('|')}';
}
