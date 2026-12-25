import '../../core/domain/clock.dart';
import '../dashboard/home_model.dart';
import 'ics_writer.dart';

export '../../core/domain/clock.dart' show parseClock;

/// Helpers for the class routine: parsing class times, finding the next upcoming
/// class (for the countdown), and exporting the weekly routine as a recurring
/// `.ics`. Self-contained so it can be unit-tested.

const _weekdayByName = {
  'saturday': DateTime.saturday,
  'sunday': DateTime.sunday,
  'monday': DateTime.monday,
  'tuesday': DateTime.tuesday,
  'wednesday': DateTime.wednesday,
  'thursday': DateTime.thursday,
  'friday': DateTime.friday,
};

/// Whether there are no classes on a day.
typedef DayOff = bool Function(DateTime day);

/// The next occurrence of a session's start at-or-after [from] that isn't on a
/// day [off]. Returns null if the session has no parseable day/time.
DateTime? nextOccurrence(ClassSession s, DateTime from, {DayOff? off}) {
  final wd = _weekdayByName[s.day.trim().toLowerCase()];
  final hm = parseClock(s.start);
  if (wd == null || hm == null) return null;
  final days = (wd - from.weekday) % 7;
  // Counted in calendar days, so the clock time stays right across a clock
  // change.
  DateTime at(int day) =>
      DateTime(from.year, from.month, from.day + day, hm.$1, hm.$2);
  final first = at(days).isBefore(from) ? days + 7 : days;
  // No break is longer than this.
  for (var week = 0; week < 10; week++) {
    final next = at(first + 7 * week);
    if (!(off?.call(next) ?? false)) return next;
  }
  return null;
}

/// The next class across the whole routine relative to [now] (the soonest
/// upcoming session), with its start time. Null if nothing is schedulable.
({ClassSession session, DateTime start})? nextClass(
    List<ClassSession> routine, DateTime now,
    {DayOff? off}) {
  ({ClassSession session, DateTime start})? best;
  for (final s in routine) {
    final at = nextOccurrence(s, now, off: off);
    if (at == null) continue;
    if (best == null || at.isBefore(best.start)) {
      best = (session: s, start: at);
    }
  }
  return best;
}

/// True when [now] falls within a session's start–end window today.
bool isOngoing(ClassSession s, DateTime now) {
  final wd = _weekdayByName[s.day.trim().toLowerCase()];
  if (wd != now.weekday) return false;
  final start = clockMinutes(s.start), end = clockMinutes(s.end);
  if (start == null || end == null) return false;
  final minutes = now.hour * 60 + now.minute;
  return minutes >= start && minutes < end;
}

// ---------------------------------------------------------------------------
// ICS export (weekly recurring events).
// ---------------------------------------------------------------------------

const _icalDayByWeekday = {
  DateTime.monday: 'MO',
  DateTime.tuesday: 'TU',
  DateTime.wednesday: 'WE',
  DateTime.thursday: 'TH',
  DateTime.friday: 'FR',
  DateTime.saturday: 'SA',
  DateTime.sunday: 'SU',
};

/// Build a weekly-recurring `.ics` for the routine. Each session becomes a
/// VEVENT whose first occurrence is the next instance of its weekday/time, with
/// `RRULE:FREQ=WEEKLY` so it repeats to the end of the trimester: the day [until]
/// or, without one that is still ahead, about as long as a trimester takes. Times
/// are floating (local) so they show at the same clock time wherever the calendar
/// app is.
String routineIcs(
  List<ClassSession> routine, {
  String calendarName = 'Class Routine',
  DateTime? from,
  DateTime? until,
  DateTime? stampNow,
}) {
  final now = from ?? DateTime.now();
  final last = until != null && until.isAfter(now)
      ? until
      : DateTime(now.year, now.month, now.day + 14 * 7);
  final end = icsLocalTime(DateTime(last.year, last.month, last.day, 23, 59));
  final stamp = icsUtcTime(stampNow ?? DateTime.now());
  final uids = <String, int>{};
  final lines = <String>[];
  for (final s in routine) {
    final start = nextOccurrence(s, now);
    if (start == null) continue;
    final endTime = parseClock(s.end);
    final ends = endTime == null
        ? start.add(const Duration(hours: 1))
        : DateTime(start.year, start.month, start.day, endTime.$1, endTime.$2);
    final section = s.section == null ? '' : ' (${s.section})';

    // Built from the class itself, so importing a later export updates the same
    // event instead of adding or overwriting another.
    final day = _icalDayByWeekday[start.weekday];
    final base = [
      s.courseCode,
      s.section,
      day,
      icsLocalTime(start).split('T')[1]
    ].nonNulls.join('-').replaceAll(RegExp(r'\s+'), '');
    final repeats = uids.update(base, (n) => n + 1, ifAbsent: () => 0);
    final uid = repeats == 0 ? base : '$base-$repeats';

    lines.addAll([
      'BEGIN:VEVENT',
      'UID:${icsText('routine-$uid')}@opencampus',
      'DTSTAMP:$stamp',
      'DTSTART:${icsLocalTime(start)}',
      'DTEND:${icsLocalTime(ends)}',
      'RRULE:FREQ=WEEKLY;UNTIL=$end;BYDAY=$day',
      'SUMMARY:${icsText('${s.title ?? s.courseCode}$section')}',
      if (s.room != null) 'LOCATION:${icsText('Room ${s.room}')}',
      'END:VEVENT',
    ]);
  }
  return icsDocument(lines,
      product: 'Class Routine', calendarName: calendarName);
}
