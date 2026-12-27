const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "January 2026".
String monthYear(DateTime d) => '${_monthNames[d.month - 1]} ${d.year}';

/// "Jan".
String monthShort(DateTime d) => _months[d.month - 1];

/// "Monday".
String weekdayName(DateTime d) => _weekdays[d.weekday - 1];

/// Days from Saturday, on which UIU's week starts: 0 to 6.
int weekIndex(DateTime d) => (d.weekday + 1) % 7;

/// [weekIndex] of a day by its name; null if it isn't one.
int? weekIndexOf(String day) {
  final i = _weekdays
      .indexWhere((name) => name.toLowerCase() == day.trim().toLowerCase());
  return i < 0 ? null : (i + 2) % 7;
}

/// "Monday" to "Mon".
String shortDay(String day) => day.length > 3 ? day.substring(0, 3) : day;

/// Calendar days from [from] to [to], ignoring the time of day; negative when
/// [to] is earlier. Counted in UTC, where every day has 24 hours.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// "Past", "Today", "Tomorrow" or "In 5 days".
String relativeDay(int days) => switch (days) {
      < 0 => 'Past',
      0 => 'Today',
      1 => 'Tomorrow',
      _ => 'In $days days',
    };
