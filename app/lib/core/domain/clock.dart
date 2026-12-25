final _clock = RegExp(r'^(\d{1,2}):(\d{1,2})(?::\d{2})?\s*(AM|PM)?$');

/// Parse a clock string ("08:30 AM", "1:50 PM", "13:50") to 24-hour
/// (hour, minute). Null if it isn't a valid time of day.
(int, int)? parseClock(String? raw) {
  if (raw == null) return null;
  final m = _clock.firstMatch(raw.trim().toUpperCase());
  if (m == null) return null;
  var h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  final period = m.group(3);
  if (period == 'PM' && h != 12) h += 12;
  if (period == 'AM' && h == 12) h = 0;
  if (h > 23 || min > 59) return null;
  return (h, min);
}

/// [parseClock] as minutes since midnight.
int? clockMinutes(String? raw) {
  final t = parseClock(raw);
  return t == null ? null : t.$1 * 60 + t.$2;
}
