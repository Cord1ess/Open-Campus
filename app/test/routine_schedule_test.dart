import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/academics/class_days.dart';
import 'package:open_campus/features/academics/next_class.dart';
import 'package:open_campus/features/academics/routine_schedule.dart';
import 'package:open_campus/features/dashboard/home_model.dart';

void main() {
  ClassSession s(String day, String start, String end) => ClassSession(
      day: day, courseCode: 'CSE 1234', section: 'A', start: start, end: end);

  test('parseClock handles 12h and 24h', () {
    expect(parseClock('08:30 AM'), (8, 30));
    expect(parseClock('1:50 PM'), (13, 50));
    expect(parseClock('12:00 AM'), (0, 0));
    expect(parseClock('12:00 PM'), (12, 0));
    expect(parseClock('13:50'), (13, 50));
    expect(parseClock('garbage'), isNull);
  });

  test('nextClass finds the upcoming weekday and time', () {
    final routine = [s('Wednesday', '10:00 AM', '11:00 AM')];
    expect(nextClass(routine, DateTime(2026, 7, 1, 9))!.start,
        DateTime(2026, 7, 1, 10),
        reason: 'later on the same day');
    expect(nextClass(routine, DateTime(2026, 7, 1, 11))!.start,
        DateTime(2026, 7, 8, 10),
        reason: 'next week once it has started');
    expect(
        nextClass([s('Someday', '10:00 AM', '')], DateTime(2026, 7)), isNull);
  });

  test('nextClass picks the soonest across the routine', () {
    final now = DateTime(2026, 7, 1, 9, 0); // Wed
    final routine = [
      s('Friday', '09:00 AM', '10:00 AM'),
      s('Wednesday', '02:00 PM', '03:00 PM'),
      s('Wednesday', '10:00 AM', '11:00 AM'),
    ];
    final n = nextClass(routine, now);
    expect(n!.start, DateTime(2026, 7, 1, 10, 0)); // Wed 10am is soonest
  });

  test('isOngoing detects a live class', () {
    final now = DateTime(2026, 7, 1, 10, 30); // Wed 10:30
    expect(isOngoing(s('Wednesday', '10:00 AM', '11:00 AM'), now), isTrue);
    expect(isOngoing(s('Wednesday', '11:00 AM', '12:00 PM'), now), isFalse);
    expect(isOngoing(s('Thursday', '10:00 AM', '11:00 AM'), now), isFalse);
  });

  /// UIU's calendar of Fall 2026, in its own words.
  final fall = AcademicCalendar.fromJson({
    'term': 'Fall 2026',
    'program': 'Undergraduate',
    'events': [
      for (final (event, start, end) in [
        ('Classes Begin', '2026-10-27', null),
        ('Regular Saturday Class (online)', '2026-11-05', null),
        ('Mid-Term Exam', '2026-12-05', '2026-12-12'),
        ('Holiday: Victory Day', '2026-12-16', null),
        ('Regular Wednesday Class (online)', '2026-12-17', null),
        ('Regular Saturday Class (online)', '2026-12-31', null),
        ('Classes will remain suspended', '2027-01-21', '2027-01-24'),
        ('Final Exam', '2027-01-25', '2027-02-01'),
        ('Last day of Grade Submission', '2027-02-04', null),
      ])
        {'event': event, 'start_date': start, 'end_date': end ?? start},
    ],
  });
  final days = ClassDays(fall);
  const saturday = 0, wednesday = 4;

  test('the calendar tells which classes are held on a day', () {
    int? on(int year, int month, int day) =>
        days.on(DateTime(year, month, day, 12));
    expect(on(2026, 10, 24), isNull, reason: 'not begun');
    expect(on(2026, 10, 28), wednesday);
    expect(on(2026, 11, 5), saturday, reason: 'moved to a Thursday');
    expect(on(2026, 12, 5), isNull, reason: 'exams');
    expect(on(2026, 12, 16), isNull, reason: 'a holiday');
    expect(on(2026, 12, 17), wednesday);
    expect(on(2026, 12, 19), saturday);
    expect(on(2027, 1, 23), isNull, reason: 'suspended');
    expect(on(2027, 2, 6), isNull, reason: 'over');
    expect(days.over(DateTime(2027, 1, 24)), isFalse);
    expect(days.over(DateTime(2027, 2, 6)), isTrue);
    expect(days.online(DateTime(2026, 12, 31)), isTrue);
    expect(days.online(DateTime(2027, 1, 2)), isFalse);
  });

  test('every way UIU writes a moved day is read', () {
    int? moved(String event) => ClassDays(AcademicCalendar.fromJson({
          'events': [
            {'event': event, 'start_date': '2026-04-13'},
          ],
        })).movedTo(DateTime(2026, 4, 13));
    expect(moved('Regular Saturday Classes'), 0);
    expect(moved('Make-up class: Regular Tuesday Classes'), 3);
    expect(moved('Make-up class (Wednesday)'), 4);
    for (final other in [
      'Make-up class',
      'Regular Saturday and Sunday Classes',
      'Classes resume on Saturday',
      'Regular office hours on Saturday',
    ]) {
      expect(moved(other), isNull, reason: other);
    }
  });

  test('the next class follows the calendar', () {
    final routine = [
      s('Saturday', '10:00 AM', '11:00 AM'),
      s('Wednesday', '02:00 PM', '03:00 PM'),
    ];
    ClassNow? at(DateTime now) => ClassNow.of(routine, now, days: days);
    expect(at(DateTime(2026, 10, 1))!.target, DateTime(2026, 10, 28, 14));
    expect(at(DateTime(2026, 12, 2, 16))!.target, DateTime(2026, 12, 17, 14),
        reason: 'neither in the exams nor on the holiday');
    expect(at(DateTime(2026, 12, 30, 16))!.target, DateTime(2026, 12, 31, 10));
    final live = at(DateTime(2026, 12, 31, 10, 30))!;
    expect((live.live, live.session.day), (true, 'Saturday'));
    expect(at(DateTime(2027, 1, 20, 14, 30))!.live, isTrue);
    expect(at(DateTime(2027, 1, 20, 16)), isNull, reason: 'that was the last');
    expect(ClassNow.of(routine, DateTime(2027, 1, 20, 16))!.target,
        DateTime(2027, 1, 23, 10),
        reason: 'without a calendar every week is alike');
  });

  test('exported classes follow the calendar', () {
    final ics = routineIcs([s('Saturday', '10:00 AM', '11:00 AM')],
        from: DateTime(2026, 11, 20), days: days, until: fall.end);
    List<String> all(String name) => [
          for (final m
              in RegExp('^$name:(.*)\r\$', multiLine: true).allMatches(ics))
            m[1]!
        ];
    expect(all('DTSTART'), ['20261121T100000', '20261231T100000']);
    expect(all('RRULE'), ['FREQ=WEEKLY;UNTIL=20270124T235900;BYDAY=SA']);
    expect(all('EXDATE'),
        ['20261205T100000', '20261212T100000', '20270123T100000']);
    expect(all('LOCATION'), ['Online']);
    expect(all('UID').toSet(), hasLength(2));
  });

  test('exported classes end with the trimester', () {
    String rule(DateTime? until) => RegExp('RRULE:.*')
        .firstMatch(routineIcs([s('Wednesday', '10:00 AM', '11:00 AM')],
            from: DateTime(2026, 7, 1, 9), until: until))![0]!
        .trim();
    expect(rule(DateTime(2026, 9, 20)),
        'RRULE:FREQ=WEEKLY;UNTIL=20260920T235900;BYDAY=WE');
    const usual = 'RRULE:FREQ=WEEKLY;UNTIL=20261007T235900;BYDAY=WE';
    expect(rule(null), usual);
    expect(rule(DateTime(2026, 5, 1)), usual, reason: 'of an old calendar');
  });

  test('routineIcs builds weekly recurring VEVENTs', () {
    final ics = routineIcs(
      [s('Wednesday', '10:00 AM', '11:00 AM')],
      from: DateTime(2026, 7, 1, 9, 0),
      stampNow: DateTime.utc(2026, 6, 30, 12),
    );
    expect(ics.contains('BEGIN:VCALENDAR\r\n'), isTrue);
    expect(ics.contains('RRULE:FREQ=WEEKLY;'), isTrue);
    expect(ics.contains('DTSTART:20260701T100000'), isTrue);
    expect(ics.contains('DTEND:20260701T110000'), isTrue);
    expect(ics.contains('SUMMARY:CSE 1234 (A)'), isTrue);
    expect(ics.endsWith('\r\n'), isTrue);
  });

  test('a class keeps its UID whatever else is exported with it', () {
    String uids(List<ClassSession> routine, DateTime from) => RegExp(r'UID:.*')
        .allMatches(routineIcs(routine, from: from))
        .map((m) => m[0]!.trim())
        .join('\n');
    final math = s('Sunday', '08:30 AM', '09:50 AM');
    final physics = s('Wednesday', '08:30 AM', '09:50 AM');
    final alone = uids([physics], DateTime(2026, 7, 1));
    final together = uids([math, physics], DateTime(2026, 9, 5));
    expect(together.split('\n'), contains(alone));
    expect(together.split('\n').toSet(), hasLength(2));
    expect(uids([math, math], DateTime(2026, 7, 1)).split('\n').toSet(),
        hasLength(2),
        reason: 'UIDs in one file must differ');
  });
}
