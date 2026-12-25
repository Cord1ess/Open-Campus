import 'dart:convert';

/// Building blocks for iCalendar (.ics) files that follow RFC 5545 strictly;
/// calendar apps reject files that don't.

const _crlf = '\r\n';

String _two(int v) => v.toString().padLeft(2, '0');

/// `YYYYMMDD`
String icsDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';

/// `YYYYMMDDTHHMMSS`: a wall-clock time without a time zone.
String icsLocalTime(DateTime d) =>
    '${icsDate(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';

String icsUtcTime(DateTime d) => '${icsLocalTime(d.toUtc())}Z';

/// Escape a TEXT value (§3.3.11).
String icsText(String s) => s
    .replaceAll('\\', '\\\\')
    .replaceAll(',', '\\,')
    .replaceAll(';', '\\;')
    .replaceAll(RegExp(r'\r\n?|\n'), '\\n');

/// A complete calendar around the content lines of its events, folded and
/// CRLF-terminated.
String icsDocument(
  Iterable<String> eventLines, {
  required String product,
  String? calendarName,
}) =>
    [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Open Campus//$product//EN',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      if (calendarName != null) 'X-WR-CALNAME:${icsText(calendarName)}',
      ...eventLines,
      'END:VCALENDAR',
    ].map((line) => '${_fold(line)}$_crlf').join();

/// Fold a content line to at most 75 octets, continuation lines starting with a
/// space (§3.1), without splitting a multi-byte character.
String _fold(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length <= 75) return line;
  final out = StringBuffer();
  var start = 0;
  while (start < bytes.length) {
    var end = (start + (start == 0 ? 75 : 74)).clamp(0, bytes.length);
    // 0b10xxxxxx is a continuation byte.
    while (end < bytes.length && (bytes[end] & 0xC0) == 0x80) {
      end--;
    }
    if (start > 0) out.write('$_crlf ');
    out.write(utf8.decode(bytes.sublist(start, end)));
    start = end;
  }
  return out.toString();
}
