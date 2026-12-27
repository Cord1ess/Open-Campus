import '../../core/domain/clock.dart';
import '../../shared/dates.dart';
import '../dashboard/home_model.dart';
import 'class_days.dart';
import 'ics_writer.dart';

export '../../core/domain/clock.dart' show parseClock;

/// Helpers for the class routine: parsing class times, finding the next upcoming
/// class (for the countdown), and exporting the weekly routine as a recurring
/// `.ics`. Self-contained so it can be unit-tested.

/// How far ahead a class is looked for: longer than any break.
const _ahead = 120;

int? _heldOn(ClassDays? days, DateTime day) =>
    days == null ? weekIndex(day) : days.on(day);

/// The next start of a class of [routine] from [now] on. Null if there is none
/// that can be read, or none before the trimester ends.
({ClassSession session, DateTime start})? nextClass(
    List<ClassSession> routine, DateTime now,
    {ClassDays? days}) {
  for (var d = 0; d < _ahead; d++) {
    final weekday = _heldOn(days, DateTime(now.year, now.month, now.day + d));
    ({ClassSession session, DateTime start})? best;
    for (final s in routine) {
      if (weekday == null || weekIndexOf(s.day) != weekday) continue;
      final time = parseClock(s.start);
      if (time == null) continue;
      // Counted in calendar days, so the clock time stays right across a clock
      // change.
      final at = DateTime(now.year, now.month, now.day + d, time.$1, time.$2);
      if (!at.isBefore(now) && (best == null || at.isBefore(best.start))) {
        best = (session: s, start: at);
      }
    }
    if (best != null) return best;
  }
  return null;
}

/// Whether [now] is within a class that is held today.
bool isOngoing(ClassSession s, DateTime now, {ClassDays? days}) {
  final day = weekIndexOf(s.day);
  if (day == null || day != _heldOn(days, now)) return false;
  final start = clockMinutes(s.start), end = clockMinutes(s.end);
  if (start == null || end == null) return false;
  final minutes = now.hour * 60 + now.minute;
  return minutes >= start && minutes < end;
}

// ---------------------------------------------------------------------------
// ICS export (weekly recurring events).
// ---------------------------------------------------------------------------

/// By [weekIndex].
const _icalDays = ['SA', 'SU', 'MO', 'TU', 'WE', 'TH', 'FR'];

/// The routine as an `.ics`: each class repeats weekly from its next day to the
/// end of the trimester, without the days on which [days] has no classes and with
/// those to which UIU moved them. It ends with the classes, or on [until], or
/// about as long after [from] as a trimester takes. Times are floating (local) so
/// they show at the same clock time wherever the calendar app is.
String routineIcs(
  List<ClassSession> routine, {
  String calendarName = 'Class Routine',
  DateTime? from,
  ClassDays? days,
  DateTime? until,
  DateTime? stampNow,
}) {
  final now = from ?? DateTime.now();
  DateTime day(DateTime d, [int plus = 0]) =>
      DateTime(d.year, d.month, d.day + plus);
  final last = [
        if (days?.exams case final exams?) day(exams, -1),
        if (until != null) day(until),
      ].where((d) => d.isAfter(now)).firstOrNull ??
      day(now, 14 * 7);
  final stamp = icsUtcTime(stampNow ?? DateTime.now());
  final uids = <String, int>{};
  final lines = <String>[];
  for (final s in routine) {
    final weekday = weekIndexOf(s.day);
    final starts = parseClock(s.start);
    if (weekday == null || starts == null) continue;
    final ends = parseClock(s.end);
    DateTime at(DateTime d, (int, int) time) =>
        DateTime(d.year, d.month, d.day, time.$1, time.$2);

    DateTime? first;
    final skipped = <DateTime>[], moved = <DateTime>[];
    for (var d = day(now); !d.isAfter(last); d = day(d, 1)) {
      final start = at(d, starts);
      if (start.isBefore(now)) continue;
      final held = _heldOn(days, d) == weekday;
      if (weekIndex(d) != weekday) {
        if (held) moved.add(start);
      } else if (held) {
        first ??= start;
      } else if (first != null) {
        skipped.add(start);
      }
    }

    // Built from the class itself, so importing a later export updates the same
    // event instead of adding or overwriting another.
    final byDay = _icalDays[weekday];
    final base = [
      s.courseCode,
      s.section,
      byDay,
      icsLocalTime(at(now, starts)).split('T')[1]
    ].nonNulls.join('-').replaceAll(RegExp(r'\s+'), '');
    final repeats = uids.update(base, (n) => n + 1, ifAbsent: () => 0);
    final uid = repeats == 0 ? base : '$base-$repeats';
    final section = s.section == null ? '' : ' (${s.section})';

    void add(String uid, DateTime start,
        {List<String> repeat = const [], bool online = false}) {
      final end =
          ends == null ? start.add(const Duration(hours: 1)) : at(start, ends);
      lines.addAll([
        'BEGIN:VEVENT',
        'UID:${icsText('routine-$uid')}@opencampus',
        'DTSTAMP:$stamp',
        'DTSTART:${icsLocalTime(start)}',
        'DTEND:${icsLocalTime(end)}',
        ...repeat,
        'SUMMARY:${icsText('${s.title ?? s.courseCode}$section')}',
        if (online)
          'LOCATION:Online'
        else if (s.room != null)
          'LOCATION:${icsText('Room ${s.room}')}',
        'END:VEVENT',
      ]);
    }

    if (first != null) {
      add(uid, first, repeat: [
        'RRULE:FREQ=WEEKLY;UNTIL=${icsDate(last)}T235900;BYDAY=$byDay',
        for (final d in skipped) 'EXDATE:${icsLocalTime(d)}',
      ]);
    }
    for (final d in moved) {
      add('$uid-${icsDate(d)}', d, online: days?.online(d) ?? false);
    }
  }
  return icsDocument(lines,
      product: 'Class Routine', calendarName: calendarName);
}
