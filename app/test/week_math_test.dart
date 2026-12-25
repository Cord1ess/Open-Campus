import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/term_code.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/schedule/schedule_state.dart';
import 'package:open_campus/features/schedule/week_math.dart';

WeekTime _t(int day, String from, String to) {
  int m(String s) =>
      int.parse(s.split(':')[0]) * 60 + int.parse(s.split(':')[1]);
  return WeekTime(day, m(from), m(to));
}

void main() {
  test('times are read however UCAM writes them', () {
    expect(WeekTime.tryParse('Saturday', '08:30 AM', '09:50 AM'),
        _t(0, '8:30', '9:50'));
    expect(WeekTime.tryParse(' Tuesday ', '13:50', '15:10'),
        _t(3, '13:50', '15:10'));
    expect(WeekTime.tryParse('Someday', '08:30 AM', '09:50 AM'), isNull);
    expect(WeekTime.tryParse('Sunday', '09:50 AM', '08:30 AM'), isNull);
    expect(WeekTime.tryParse('Sunday', null, '08:30 AM'), isNull);

    const slot = WeeklySlot(
        day: 'Sunday', time: '08:30 AM - 09:50 AM, 02:00 PM–03:00 PM, soon');
    expect(slot.weekTimes, [_t(1, '8:30', '9:50'), _t(1, '14:00', '15:00')]);
  });

  test('a stretch is split into what is free and what is not', () {
    final hours = _t(1, '9:00', '13:00');
    final (:free, :taken) = split(hours, [
      _t(1, '12:30', '14:00'), // runs over the end
      _t(1, '10:00', '11:00'),
      _t(1, '10:30', '11:30'), // overlaps the one before
      _t(2, '9:00', '13:00'), // another day
    ]);
    expect(free, [_t(1, '9:00', '10:00'), _t(1, '11:30', '12:30')]);
    expect(taken, [
      _t(1, '10:00', '11:00'),
      _t(1, '11:00', '11:30'),
      _t(1, '12:30', '13:00'),
    ]);
    expect(split(hours, const []).free, [hours]);
    expect(split(hours, [_t(1, '8:00', '14:00')]).free, isEmpty);
  });

  test('breaks lie between the classes of one day', () {
    expect(
        breaks([
          _t(0, '11:11', '12:30'),
          _t(0, '8:30', '9:50'),
          _t(0, '12:31', '13:50'), // a minute is no break
          _t(1, '8:30', '9:50'),
        ]),
        [_t(0, '9:50', '11:11')]);
    // A long class hides the end of a short one inside it.
    expect(breaks([_t(0, '8:00', '12:00'), _t(0, '9:00', '10:00')]), isEmpty);
  });

  test('counselling hours are cut where the student has class', () {
    const teacher = ScheduleTeacher(name: 'Dr. Example', initials: 'EX');
    final times = meetingTimes(teacher, const [
      WeeklySlot(day: 'Sunday', time: '09:50 AM - 12:40 PM', room: '919'),
      WeeklySlot(day: 'Sunday', time: '09:50 AM - 12:40 PM'), // listed twice
    ], [
      _t(1, '11:11', '12:30'),
    ]);
    // The ten minutes after the class are too short to be offered.
    expect([
      for (final m in times) (m.time, m.free),
    ], [
      (_t(1, '9:50', '11:11'), true),
      (_t(1, '11:11', '12:30'), false),
    ]);
    expect(times.first.room, '919');
  });

  test('durations and trimesters read like a person writes them', () {
    expect([0, 45, 60, 81].map(durationLabel),
        ['0 min', '45 min', '1 h', '1 h 21 min']);
    expect(termName(261), 'Spring 2026');
    expect(termName(253), 'Fall 2025');
    expect(termName(-1), isNull);
    expect(termName(264), isNull);
    expect(termLabel('[262] Summer 2026'), 'Summer 2026');
    expect(termLabel('2026 Spring'), 'Spring 2026');
    expect(termLabel('Thesis'), 'Thesis');
  });
}
