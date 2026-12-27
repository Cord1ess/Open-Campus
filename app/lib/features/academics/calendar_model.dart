import 'package:flutter/material.dart';

import '../../core/domain/term_code.dart';
import '../../core/json/json_read.dart';

/// Kind of academic-calendar entry — drives the icon/color. Inferred from the
/// event text since the source is free-form.
enum CalendarEventType { registration, payment, exam, holiday, classDay, other }

class CalendarEvent {
  final String id;
  final String title;
  final String? detail; // the day label, e.g. "Sat-Mon"
  final DateTime date; // start date
  final DateTime? endDate; // for multi-day ranges
  final String dateText; // raw, e.g. "Jul 4 - 6, 2026"
  final CalendarEventType type;

  const CalendarEvent({
    required this.id,
    required this.title,
    this.detail,
    required this.date,
    this.endDate,
    this.dateText = '',
    this.type = CalendarEventType.other,
  });

  /// Whether the event (or its whole range) is already over.
  bool get isPast {
    final n = DateTime.now();
    return (endDate ?? date).isBefore(DateTime(n.year, n.month, n.day));
  }

  bool covers(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(date) && !d.isAfter(endDate ?? date);
  }

  static final _aboutClasses = RegExp(
      r'\b(class(es)?|resumes?|before|after|last|begins?|starts?|ends?)\b',
      caseSensitive: false);

  /// Whether there are no classes: a holiday, but not "Classes resume after Eid".
  bool get isDayOff =>
      type == CalendarEventType.holiday && !_aboutClasses.hasMatch(title);

  /// Integer id for the notification system, which keeps it across app updates.
  int get notificationId => stableNotificationId(id);

  IconData get icon => switch (type) {
        CalendarEventType.registration => Icons.app_registration_outlined,
        CalendarEventType.payment => Icons.payments_outlined,
        CalendarEventType.exam => Icons.edit_note_outlined,
        CalendarEventType.holiday => Icons.beach_access_outlined,
        CalendarEventType.classDay => Icons.menu_book_outlined,
        CalendarEventType.other => Icons.event_outlined,
      };

  /// [keyPrefix] namespaces the id (and thus the notification id) to a specific
  /// calendar/term, so an event with the same date+title in two calendars —
  /// e.g. the Undergraduate and Graduate "Eid Holiday" — gets a DISTINCT id.
  /// Without it, both would collide: setting a reminder on one would toggle the
  /// other, and their scheduled notifications would overwrite each other.
  factory CalendarEvent.fromJson(Map<String, dynamic> j,
      {String keyPrefix = ''}) {
    final event = (j['event'] ?? '').toString();
    final start = _parseIso(j['start_date']) ?? DateTime(1970);
    return CalendarEvent(
      // Include end date + day too, not just start+title, so same-day distinct
      // events don't share an id within one calendar either.
      id: '$keyPrefix|${j['start_date'] ?? ''}|${j['end_date'] ?? ''}'
          '|${j['day'] ?? ''}|$event',
      // UIU marks some dates with asterisks for a footnote that isn't here.
      title: event.replaceFirst(RegExp(r'[\s*]+$'), ''),
      detail: (j['day'] ?? '').toString(),
      date: start,
      endDate: _parseIso(j['end_date']),
      dateText: (j['date_text'] ?? '').toString(),
      type: _inferType(event),
    );
  }
}

/// 31-bit FNV-1a. Unlike [String.hashCode] it never changes between Dart
/// versions, so a reminder scheduled by an older build can still be cancelled.
int stableNotificationId(String key) {
  var h = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    h = ((h ^ unit) * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

/// Match a whole word (not a substring) so short tokens like "fee" don't fire on
/// "coffee"/"feedback" and "class" on "classroom allocation".
bool _hasWord(String text, String word) =>
    RegExp('\\b${RegExp.escape(word)}\\b').hasMatch(text);

/// Parse an installment ordinal from free text: "1st"/"2nd"/"3rd"/"4th" or the
/// words "first".."fourth". Returns null if none present (caller falls back to
/// encounter position). [text] is expected lower-cased.
int? _parseOrdinal(String text) {
  final digit = RegExp(r'\b([1-9])\s*(?:st|nd|rd|th)\b').firstMatch(text);
  if (digit != null) return int.tryParse(digit.group(1)!);
  const words = {'first': 1, 'second': 2, 'third': 3, 'fourth': 4};
  for (final entry in words.entries) {
    if (_hasWord(text, entry.key)) return entry.value;
  }
  return null;
}

DateTime? _parseIso(dynamic v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

CalendarEventType _inferType(String text) {
  final t = text.toLowerCase();
  // Short/ambiguous tokens use whole-word matching (_hasWord); unambiguous
  // longer phrases can stay as substrings.
  if (t.contains('registration') ||
      t.contains('advising') ||
      t.contains('add/drop') ||
      _hasWord(t, 'withdraw')) {
    return CalendarEventType.registration;
  }
  if (t.contains('payment') ||
      t.contains('installment') ||
      t.contains('instalment') ||
      t.contains('tuition') ||
      _hasWord(t, 'fee') ||
      _hasWord(t, 'fees') ||
      _hasWord(t, 'fine')) {
    return CalendarEventType.payment;
  }
  if (_hasWord(t, 'exam') ||
      t.contains('mid-term') ||
      t.contains('midterm') ||
      _hasWord(t, 'final') ||
      t.contains('finals')) {
    return CalendarEventType.exam;
  }
  if (t.contains('holiday') ||
      _hasWord(t, 'eid') ||
      t.contains('closed') ||
      t.contains('vacation') ||
      t.contains('puja') ||
      _hasWord(t, 'break')) {
    return CalendarEventType.holiday;
  }
  if (t.contains('semester begin') ||
      t.contains('classes begin') ||
      t.contains('class resume') ||
      _hasWord(t, 'class') ||
      _hasWord(t, 'classes')) {
    return CalendarEventType.classDay;
  }
  return CalendarEventType.other;
}

/// One academic calendar (a term + program) with its events.
class AcademicCalendar {
  final String title;
  final String term; // "Spring 2026"
  final String program; // "Undergraduate"
  final bool revised;
  final List<CalendarEvent> events;

  const AcademicCalendar({
    required this.title,
    required this.term,
    required this.program,
    required this.revised,
    required this.events,
  });

  factory AcademicCalendar.fromJson(Map<String, dynamic> j) {
    final term = (j['term'] ?? '').toString();
    final program = (j['program'] ?? '').toString();
    // Namespace each event's id by term+program so identical events across two
    // calendars don't collide (see CalendarEvent.fromJson keyPrefix).
    final keyPrefix = '$term|$program';
    return AcademicCalendar(
      title: (j['title'] ?? '').toString(),
      term: term,
      program: program,
      revised: j['revised'] == true,
      events: [
        // The date is best effort on the server; an event without one can't be
        // placed on a calendar.
        for (final e in readList(j['events'], (e) => e))
          if (_parseIso(e['start_date']) != null)
            CalendarEvent.fromJson(e, keyPrefix: keyPrefix),
      ]..sort((a, b) => a.date.compareTo(b.date)),
    );
  }

  /// The next upcoming event (range not yet over). Null if all are past.
  CalendarEvent? get nextEvent {
    for (final e in events) {
      if (!e.isPast) return e;
    }
    return null;
  }

  /// The holiday or exams [day] falls into.
  CalendarEvent? noteOn(DateTime day) => events
      .where((e) =>
          (e.type == CalendarEventType.holiday ||
              e.type == CalendarEventType.exam) &&
          e.covers(day))
      .firstOrNull;

  static final _withdrawal = RegExp(r'\bwithdraw', caseSensitive: false);
  static final _midTerm = RegExp(r'\bmid', caseSensitive: false);
  static final _final = RegExp(r'\bfinal\b', caseSensitive: false);

  /// The time in which leaving a course is a question: from the mid-term exams to
  /// the last day to withdraw. Without that day it ends with the final exams, and
  /// [deadline] is null. Null if the calendar has no such dates.
  ({DateTime from, DateTime until, DateTime? deadline})? get withdrawal {
    CalendarEvent? exam(RegExp name) => events
        .where(
            (e) => e.type == CalendarEventType.exam && name.hasMatch(e.title))
        .firstOrNull;
    final last = events.where((e) => _withdrawal.hasMatch(e.title)).lastOrNull;
    final from = exam(_midTerm)?.date;
    final deadline = last?.endDate ?? last?.date;
    final until = deadline ?? exam(_final)?.date;
    return from == null || until == null
        ? null
        : (from: from, until: until, deadline: deadline);
  }

  bool isDayOff(DateTime day) => events.any((e) => e.isDayOff && e.covers(day));

  /// The last day it says something about.
  DateTime? get end => events.isEmpty
      ? null
      : events
          .map((e) => e.endDate ?? e.date)
          .reduce((a, b) => b.isAfter(a) ? b : a);

  /// The next [n] upcoming events (ranges not yet over), in date order.
  List<CalendarEvent> nextEvents(int n) {
    final out = <CalendarEvent>[];
    for (final e in events) {
      if (!e.isPast) {
        out.add(e);
        if (out.length >= n) break;
      }
    }
    return out;
  }

  /// Tuition installment deadlines for this term, in date order (1st, 2nd, 3rd…).
  /// Detected from payment-type events whose text mentions an installment.
  /// Events are already date-sorted, so this preserves chronological order.
  List<InstallmentDeadline> get installmentDeadlines {
    final out = <InstallmentDeadline>[];
    for (final e in events) {
      if (e.type != CalendarEventType.payment) continue;
      final t = e.title.toLowerCase();
      if (!t.contains('installment') && !t.contains('instalment')) continue;
      // Prefer the ordinal parsed from the title ("1st"/"first" installment) so
      // the label is correct even when the calendar omits an earlier one; only
      // fall back to encounter-position when the text has no ordinal.
      final parsed = _parseOrdinal(t);
      // The deadline is the END of the range if it's a span, else the single date.
      out.add(InstallmentDeadline(
        ordinal: parsed ?? out.length + 1,
        deadline: e.endDate ?? e.date,
        title: e.title,
        dateText: e.dateText,
      ));
    }
    return out;
  }
}

/// A single tuition installment deadline, derived from the academic calendar.
class InstallmentDeadline {
  final int ordinal; // 1, 2, 3 — order within the term
  final DateTime deadline; // the last day to pay
  final String title; // raw calendar event text
  final String dateText; // e.g. "Jul 6, 2026"

  const InstallmentDeadline({
    required this.ordinal,
    required this.deadline,
    required this.title,
    required this.dateText,
  });
}

class AcademicCalendarData {
  final List<AcademicCalendar> calendars;
  const AcademicCalendarData({required this.calendars});

  factory AcademicCalendarData.fromJson(Map<String, dynamic> j) =>
      AcademicCalendarData(
        calendars: readList(j['calendars'], AcademicCalendar.fromJson),
      );

  static final _graduate = RegExp(
      r'\b(m\.?\s?sc|m\.?\s?s|e?mba|m\.?\s?b\.?\s?a|mds|masters?)\b',
      caseSensitive: false);

  /// The calendars for students of [programme] ("B.Sc. in CSE"); one that isn't
  /// known is taken as undergraduate.
  List<AcademicCalendar> _of(String? programme) {
    final graduate = _graduate.hasMatch(programme ?? '');
    bool under(AcademicCalendar c) =>
        c.program.toLowerCase().contains('undergrad');
    if (graduate) return [...calendars.where((c) => !under(c))];
    return calendars.any(under) ? [...calendars.where(under)] : calendars;
  }

  /// The calendar of a trimester ([termCode]). Null if there is none for the
  /// programme: another one's dates would be wrong.
  AcademicCalendar? calendarOf(int term, {String? programme}) =>
      _of(programme).where((c) => termCode(c.term) == term).firstOrNull;

  /// The calendar to show first: of the trimester [current] while it has dates to
  /// come, else of the earliest one that does. UIU publishes the next trimester's
  /// before the exams of this one.
  AcademicCalendar? calendarNow({int? current, String? programme}) {
    final own = _of(programme);
    final pool = own.isEmpty ? calendars : own;
    AcademicCalendar? best;
    for (final c in pool) {
      if (c.nextEvent == null) continue;
      final term = termCode(c.term);
      if (term == current) return c;
      if (best == null || term < termCode(best.term)) best = c;
    }
    return best ?? pool.firstOrNull;
  }
}
