import 'calendar_model.dart';
import 'ics_writer.dart';

/// Builds Google Calendar "add event" links and strictly RFC 5545–compliant
/// iCalendar (.ics) documents for the academic calendar.
///
/// All academic-calendar entries are ALL-DAY, so we use the date-only value form
/// (`VALUE=DATE`, `YYYYMMDD`) where the END date is EXCLUSIVE — a one-day event
/// on the 6th is `20260706`→`20260707`; a range 4–6 is `20260704`→`20260707`.
class GoogleCalendar {
  /// The day after the event's last day. (Adding 24 hours instead would repeat
  /// or skip a date where clocks change.)
  static DateTime _exclusiveEnd(CalendarEvent e) {
    final last = e.endDate ?? e.date;
    return DateTime(last.year, last.month, last.day + 1);
  }

  /// A link that adds a single [event] to the user's Google Calendar. This is a
  /// plain `https://` URL (the most reliable cross-platform path — it just opens
  /// Google Calendar with the event prefilled, no file handling needed).
  static String eventUrl(CalendarEvent e, {String? calendarName}) {
    final details = StringBuffer();
    if (e.detail != null && e.detail!.isNotEmpty) {
      details.writeln('Day: ${e.detail}');
    }
    if (calendarName != null) details.writeln('From: $calendarName');
    details.write('Added from Open Campus');

    final params = {
      'action': 'TEMPLATE',
      'text': e.title,
      'dates': '${icsDate(e.date)}/${icsDate(_exclusiveEnd(e))}',
      'details': details.toString(),
    };
    final query = params.entries
        .map((p) => '${p.key}=${Uri.encodeQueryComponent(p.value)}')
        .join('&');
    return 'https://calendar.google.com/calendar/render?$query';
  }

  /// A strictly RFC 5545–compliant iCalendar document containing ALL [events] —
  /// the standard way to import a whole calendar into Google / Apple / Outlook.
  static String icsFor(List<CalendarEvent> events,
      {String? calendarName, DateTime? stampNow}) {
    final stamp = icsUtcTime(stampNow ?? DateTime.now());
    return icsDocument(
      [
        for (final e in events) ...[
          'BEGIN:VEVENT',
          // Must be unique and stable, or importing again duplicates or drops
          // events.
          'UID:${icsText(e.id)}@opencampus',
          'DTSTAMP:$stamp',
          'DTSTART;VALUE=DATE:${icsDate(e.date)}',
          'DTEND;VALUE=DATE:${icsDate(_exclusiveEnd(e))}',
          'SUMMARY:${icsText(e.title)}',
          if (e.detail != null && e.detail!.isNotEmpty)
            'DESCRIPTION:${icsText('Day: ${e.detail}')}',
          'END:VEVENT',
        ],
      ],
      product: 'Academic Calendar',
      calendarName: calendarName,
    );
  }
}
