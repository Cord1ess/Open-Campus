import '../../shared/dates.dart';
import 'calendar_model.dart';

final _begin =
    RegExp(r'\bclass(es)?\s+(begin|start|commence)', caseSensitive: false);
final _exam = RegExp(
    r'^\s*(mid|final)[\s-]*(term)?\s*exam(ination)?s?(\s+week)?\s*$',
    caseSensitive: false);
final _final = RegExp(r'^\s*final', caseSensitive: false);
final _suspended = RegExp(r'\bclass(es)?\b.*\bsuspended', caseSensitive: false);

/// A holiday's text with one of these is about the classes around it: "Classes
/// resume after Eid".
final _aboutClasses = RegExp(
    r'\b(class(es)?|resumes?|before|after|last|begins?|starts?|ends?)\b',
    caseSensitive: false);
final _instead =
    RegExp(r'^\s*(regular|make-?\s?up)\b.*\bclass', caseSensitive: false);
final _dayName = RegExp(r'\b(satur|sun|mon|tues|wednes|thurs|fri)day\b',
    caseSensitive: false);
final _online = RegExp(r'\bonline\b', caseSensitive: false);

bool _isOff(CalendarEvent e) =>
    _exam.hasMatch(e.title) ||
    _suspended.hasMatch(e.title) ||
    (e.type == CalendarEventType.holiday && !_aboutClasses.hasMatch(e.title));

/// The day ([weekIndex]) whose classes are held instead: "Regular Saturday Class
/// (online)" on a Thursday. Null if the text doesn't name exactly one.
int? _heldInstead(CalendarEvent e) {
  if (!_instead.hasMatch(e.title)) return null;
  final days = {
    for (final m in _dayName.allMatches(e.title)) weekIndexOf(m[0]!)
  };
  return days.length == 1 ? days.single : null;
}

/// On which days of a trimester classes are held, as its calendar says.
class ClassDays {
  /// The first day of classes.
  final DateTime? begin;

  /// The day on which the final exams start; there are no classes from then on.
  final DateTime? exams;
  final List<CalendarEvent> _off;
  final Map<CalendarEvent, int> _moved;
  const ClassDays._(this.begin, this.exams, this._off, this._moved);

  factory ClassDays(AcademicCalendar calendar) {
    DateTime? first(bool Function(String title) test) =>
        calendar.events.where((e) => test(e.title)).firstOrNull?.date;
    return ClassDays._(
      first(_begin.hasMatch),
      first((t) => _final.hasMatch(t) && _exam.hasMatch(t)),
      [
        for (final e in calendar.events)
          if (_isOff(e)) e
      ],
      {
        for (final e in calendar.events)
          if (_heldInstead(e) case final day?) e: day,
      },
    );
  }

  CalendarEvent? _movedOn(DateTime day) =>
      _moved.keys.where((e) => e.covers(day)).firstOrNull;

  /// The weekday ([weekIndex]) whose classes are held on [day]: its own unless
  /// UIU moved those of another here. Null if there are none.
  int? on(DateTime day) {
    if (begin case final begin? when daysBetween(begin, day) < 0) return null;
    if (over(day) || _off.any((e) => e.covers(day))) return null;
    return _moved[_movedOn(day)] ?? weekIndex(day);
  }

  /// Whether the classes of the trimester are over on [day].
  bool over(DateTime day) => exams != null && daysBetween(exams!, day) >= 0;

  /// The weekday whose classes UIU moved to [day].
  int? movedTo(DateTime day) => on(day) == null ? null : _moved[_movedOn(day)];

  /// Whether the classes on [day] are held online, and so not in their rooms.
  bool online(DateTime day) => _online.hasMatch(_movedOn(day)?.title ?? '');
}
