import '../../core/domain/clock.dart';
import '../academics/marks_model.dart';
import '../dashboard/home_model.dart';
import '../sections/section_catalog_model.dart';

/// A stretch of one day of the week, in minutes since midnight.
class WeekTime {
  /// 0 is Saturday.
  final int day;
  final int start;
  final int end;
  const WeekTime(this.day, this.start, this.end);

  bool overlaps(WeekTime other) =>
      day == other.day && start < other.end && other.start < end;

  /// Null when the day or a time can't be read.
  static WeekTime? tryParse(String day, String? start, String? end) {
    final d = weekdayRank(day.trim());
    final from = clockMinutes(start), to = clockMinutes(end);
    return d > 6 || from == null || to == null || to <= from
        ? null
        : WeekTime(d, from, to);
  }

  @override
  bool operator ==(Object other) =>
      other is WeekTime &&
      other.day == day &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(day, start, end);

  @override
  String toString() => 'WeekTime($day, $start, $end)';
}

extension SessionTime on ClassSession {
  WeekTime? get weekTime => WeekTime.tryParse(day, start, end);
}

extension CatalogTime on ScheduleSlot {
  WeekTime? get weekTime => WeekTime.tryParse(day, start, end);
}

extension SlotTimes on WeeklySlot {
  /// One for each time in "08:30 AM - 09:50 AM, 02:00 PM - 03:00 PM".
  List<WeekTime> get weekTimes => [
        for (final range in time.split(','))
          if (range.split(RegExp(r'\s*[-–]\s*')) case [final from, final to])
            if (WeekTime.tryParse(day, from, to) case final t?) t,
      ];
}

/// What of [time] is left outside [busy], and what is not.
({List<WeekTime> free, List<WeekTime> taken}) split(
    WeekTime time, Iterable<WeekTime> busy) {
  final free = <WeekTime>[], taken = <WeekTime>[];
  var at = time.start;
  for (final b in busy.where(time.overlaps).toList()
    ..sort((a, b) => a.start.compareTo(b.start))) {
    if (b.end <= at) continue;
    if (b.start > at) free.add(WeekTime(time.day, at, b.start));
    final from = b.start > at ? b.start : at;
    at = b.end < time.end ? b.end : time.end;
    taken.add(WeekTime(time.day, from, at));
  }
  if (at < time.end) free.add(WeekTime(time.day, at, time.end));
  return (free: free, taken: taken);
}

/// The breaks of at least [atLeast] minutes between the classes of each day.
List<WeekTime> breaks(List<WeekTime> classes, {int atLeast = 30}) {
  final sorted = [...classes]..sort((a, b) =>
      a.day != b.day ? a.day.compareTo(b.day) : a.start.compareTo(b.start));
  final out = <WeekTime>[];
  int? day;
  var end = 0;
  for (final c in sorted) {
    if (c.day == day && c.start - end >= atLeast) {
      out.add(WeekTime(c.day, end, c.start));
    }
    end = c.day == day && end > c.end ? end : c.end;
    day = c.day;
  }
  return out;
}

/// "1 h 20 min".
String durationLabel(int minutes) => [
      if (minutes >= 60) '${minutes ~/ 60} h',
      if (minutes % 60 > 0 || minutes == 0) '${minutes % 60} min',
    ].join(' ');
