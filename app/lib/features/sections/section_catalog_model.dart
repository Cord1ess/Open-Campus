// Section catalog model — mirrors GET /catalog/sections.
//
// The catalog is the shared, per-trimester list of every course and its
// sections (faculty, room, schedule, capacity). It is the SAME for all
// students; the app filters it against the student's own pre-advised courses
// (from GET /student/advising) to build "Your Sections", and feeds it to the
// selection simulator. No live seat occupancy — `capacity` is the section's
// fixed size, not how many seats remain.

import '../../core/domain/clock.dart';
import '../../core/domain/course_code.dart';
import '../../core/json/json_read.dart';

/// Canonical week order (UIU weeks run Sat..Wed, occasionally Mon/Thu).
const List<String> kWeekDays = [
  'Saturday',
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
];

int weekdayRank(String day) {
  final i = kWeekDays.indexOf(day);
  return i < 0 ? 99 : i;
}

/// Convert a "HH:MM" (24h) or "H:MM AM/PM" (12h) string to a friendly 12-hour
/// label, e.g. "08:30" -> "8:30 AM", "13:50" -> "1:50 PM", "00:15" -> "12:15 AM".
/// Returns the input unchanged if it can't be parsed — and uses the exact same
/// parser as conflict detection, so display and scheduling never disagree.
String to12h(String hhmm) {
  final mins = clockMinutes(hhmm);
  if (mins == null) return hhmm.trim();
  final h = mins ~/ 60;
  final m = mins % 60;
  final period = h < 12 ? 'AM' : 'PM';
  var h12 = h % 12;
  if (h12 == 0) h12 = 12;
  return '$h12:${m.toString().padLeft(2, '0')} $period';
}

/// A single class meeting: a day plus a [start, end) minute-of-day interval.
class ScheduleSlot {
  final String day;
  final String start; // "HH:MM"
  final String end; // "HH:MM"

  const ScheduleSlot(
      {required this.day, required this.start, required this.end});

  factory ScheduleSlot.fromJson(Map<String, dynamic> j) => ScheduleSlot(
        day: readText(j['day']) ?? '',
        start: readText(j['start']) ?? '',
        end: readText(j['end']) ?? '',
      );

  /// Minutes since midnight for [start]; null if unparseable.
  int? get startMin => clockMinutes(start);
  int? get endMin => clockMinutes(end);

  /// True when both endpoints parse to a valid minute-of-day and start < end.
  bool get hasValidTimes {
    final s = startMin, e = endMin;
    return s != null && e != null && s < e;
  }

  /// True if this slot and [other] share a day and their time intervals
  /// overlap. Intervals are half-open [start, end): back-to-back classes
  /// (one ends 09:50, next starts 09:51) do NOT conflict.
  ///
  /// SAFETY: if either slot's time can't be parsed, we CANNOT prove they're
  /// safe, so on the SAME day we treat them as conflicting (fail safe) rather
  /// than silently scheduling one on top of the other and calling it
  /// "conflict-free". Different days never conflict regardless.
  bool conflictsWith(ScheduleSlot other) {
    if (day != other.day) return false;
    final aS = startMin, aE = endMin, bS = other.startMin, bE = other.endMin;
    if (aS == null || aE == null || bS == null || bE == null) {
      return true; // same day, unverifiable time → assume clash
    }
    return aS < bE && bS < aE;
  }
}

/// A section of a course: the atom the student actually selects.
class CatalogSection {
  final String? section;
  final String? facultyName;
  final String? facultyCode;
  final String? room;
  final double? credits;
  final int? capacity; // fixed section size, NOT remaining seats
  final List<ScheduleSlot> schedule;
  final String kind; // theory | lab | unscheduled | other

  const CatalogSection({
    this.section,
    this.facultyName,
    this.facultyCode,
    this.room,
    this.credits,
    this.capacity,
    this.schedule = const [],
    this.kind = 'other',
  });

  factory CatalogSection.fromJson(Map<String, dynamic> j) => CatalogSection(
        section: readText(j['section']),
        facultyName: readText(j['faculty_name']),
        facultyCode: readText(j['faculty_code']),
        room: readText(j['room']),
        credits: readDouble(j['credits']),
        capacity: readInt(j['capacity']),
        schedule: readList(j['schedule'], ScheduleSlot.fromJson),
        kind: readText(j['kind']) ?? 'other',
      );

  /// The distinct days this section meets, in week order.
  List<String> get days {
    final set = schedule.map((s) => s.day).toSet().toList();
    set.sort((a, b) => weekdayRank(a).compareTo(weekdayRank(b)));
    return set;
  }

  /// True if any slot of this section conflicts with any slot of [other].
  bool conflictsWith(CatalogSection other) {
    for (final a in schedule) {
      for (final b in other.schedule) {
        if (a.conflictsWith(b)) return true;
      }
    }
    return false;
  }
}

/// A course and all its offered sections.
class CatalogCourse {
  final String formalCode;
  final String? name;
  final double? credits;
  final List<CatalogSection> sections;

  const CatalogCourse({
    required this.formalCode,
    this.name,
    this.credits,
    this.sections = const [],
  });

  factory CatalogCourse.fromJson(Map<String, dynamic> j) => CatalogCourse(
        formalCode: readText(j['formal_code']) ?? '',
        name: readText(j['name']),
        credits: readDouble(j['credits']),
        sections: readList(j['sections'], CatalogSection.fromJson),
      );

  /// Distinct faculty (code -> display name) teaching this course, for filters.
  Map<String, String> get facultyByCode {
    final map = <String, String>{};
    for (final s in sections) {
      final code = s.facultyCode;
      if (code != null && !map.containsKey(code)) {
        map[code] = s.facultyName ?? code;
      }
    }
    return map;
  }
}

final _subject = RegExp(r'^[A-Za-z]+');

/// The whole catalog, plus provenance so the UI can show its capture date.
class SectionCatalogData {
  final String? trimester;
  final String? capturedAt; // when the source console data was captured
  final List<String> departments;
  final List<CatalogCourse> courses;

  SectionCatalogData({
    this.trimester,
    this.capturedAt,
    this.departments = const [],
    this.courses = const [],
  });

  factory SectionCatalogData.fromJson(Map<String, dynamic> j) =>
      SectionCatalogData(
        trimester: readText(j['trimester']),
        capturedAt: readText(j['captured_at']),
        departments: switch (j['departments']) {
          final List l => [for (final e in l) e.toString()],
          _ => const [],
        },
        courses: readList(j['courses'], CatalogCourse.fromJson),
      );

  /// The subject prefix of a course code, e.g. "CSE 1111" -> "CSE". This is how
  /// students actually group courses ("my CSE courses"), and is more meaningful
  /// than the internal numeric department id.
  static String subjectOf(String formalCode) =>
      _subject.firstMatch(formalCode.trim())?.group(0)!.toUpperCase() ?? '#';

  /// Courses grouped by subject prefix, each group sorted by code, subjects in
  /// alphabetical order.
  late final List<MapEntry<String, List<CatalogCourse>>> coursesBySubject =
      _groupBySubject();

  List<MapEntry<String, List<CatalogCourse>>> _groupBySubject() {
    final map = <String, List<CatalogCourse>>{};
    for (final c in courses) {
      (map[subjectOf(c.formalCode)] ??= []).add(c);
    }
    for (final group in map.values) {
      group.sort((a, b) => a.formalCode.compareTo(b.formalCode));
    }
    return map.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  }

  late final Map<String, CatalogCourse> _byCode = {
    // Reversed so the first of two courses with the same code wins.
    for (final c in courses.reversed) normalizeCourseCode(c.formalCode): c,
  };

  /// Case/space-insensitive lookup of a course by its formal code (e.g. the
  /// pre-advising list may format "CSE1111" vs the catalog's "CSE 1111").
  CatalogCourse? courseByCode(String code) =>
      _byCode[normalizeCourseCode(code)];
}
