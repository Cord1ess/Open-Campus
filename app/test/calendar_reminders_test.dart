import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/notifications/notification_service.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/academics/calendar_reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotifications implements NotificationService {
  bool allowed = true;
  bool broken = false;
  final scheduled = <int, DateTime>{};
  int wipes = 0;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<bool> scheduleAt(
      {required int id,
      required String title,
      required String body,
      required DateTime when}) async {
    if (broken) throw Exception('no alarms');
    if (when.isBefore(DateTime.now())) return false;
    scheduled[id] = when;
    return true;
  }

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<void> cancelAll() async {
    wipes++;
    scheduled.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final year = DateTime.now().year + 1;
  AcademicCalendarData calendar(Map<String, String> events) =>
      AcademicCalendarData.fromJson({
        'calendars': [
          {
            'term': 'Spring $year',
            'program': 'Undergraduate',
            'events': [
              for (final e in events.entries)
                {'event': e.key, 'start_date': e.value},
            ],
          },
        ],
      });
  CalendarEvent only(AcademicCalendarData d) =>
      d.calendars.single.events.single;

  late _FakeNotifications notifications;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notifications = _FakeNotifications();
  });
  CalendarReminders reminders() {
    final r = CalendarReminders(notifications: notifications);
    addTearDown(r.dispose);
    return r;
  }

  Future<List<String>?> saved() async => (await SharedPreferences.getInstance())
      .getStringList('oc_calendar_reminders');

  test('notification ids are the same in every build', () {
    // Pinned: if this changes, reminders already scheduled on users' phones can
    // no longer be cancelled.
    expect(stableNotificationId(''), 0x811c9dc5 & 0x7fffffff);
    expect(stableNotificationId('a'), 0xe40c292c & 0x7fffffff);
  });

  test('a reminder fires at 9 AM on the day and can be switched off', () async {
    final event = only(calendar({'Mid-term': '$year-03-10'}));
    final r = reminders();
    expect(await r.enable(event), ReminderResult.scheduled);
    expect(notifications.scheduled,
        {event.notificationId: DateTime(year, 3, 10, 9)});
    expect(r.state, {event.id});
    expect(await saved(), [event.id]);

    await r.disable(event);
    expect(notifications.scheduled, isEmpty);
    expect(r.state, isEmpty);
    expect(await saved(), isEmpty);
  });

  test('only what is really scheduled counts as switched on', () async {
    final future = only(calendar({'Mid-term': '$year-03-10'}));
    final past = only(calendar({'Mid-term': '2020-03-10'}));
    final r = reminders();
    expect(await r.enable(past), ReminderResult.tooLate);
    notifications.broken = true;
    expect(await r.enable(future), ReminderResult.failed);
    notifications.allowed = false;
    expect(await r.enable(future), ReminderResult.permissionDenied);
    expect(r.state, isEmpty);
    expect(await saved(), anyOf(isNull, isEmpty));
  });

  test('a reminder moves along when the event is rescheduled', () async {
    final r = reminders();
    final before = calendar({'Mid-term': '$year-03-10'});
    await r.enable(only(before));
    final after = calendar({'Mid-term': '$year-03-17'});
    await r.reconcile(after);
    expect(notifications.scheduled,
        {only(after).notificationId: DateTime(year, 3, 17, 9)});
    expect(r.state, {only(after).id});
  });

  test('a reminder of a withdrawn event is dropped', () async {
    final r = reminders();
    await r.enable(only(calendar({'Mid-term': '$year-03-10'})));
    await r.reconcile(calendar({'Something else': '$year-03-10'}));
    expect(notifications.scheduled, isEmpty);
    expect(r.state, isEmpty);
  });

  test('reminders of older versions are scheduled again under stable ids, once',
      () async {
    final data = calendar({'Mid-term': '$year-03-10', 'Final': '$year-05-10'});
    final ids = [for (final e in data.calendars.single.events) e.id];
    SharedPreferences.setMockInitialValues({'oc_calendar_reminders': ids});
    notifications.scheduled[12345] = DateTime(year, 3, 10, 9); // the old id

    final r = reminders();
    await r.reconcile(data);
    await r.reconcile(data);
    expect(notifications.wipes, 1);
    expect(notifications.scheduled.keys.toSet(),
        ids.map(stableNotificationId).toSet());
    expect(r.state, ids.toSet());
  });
}
