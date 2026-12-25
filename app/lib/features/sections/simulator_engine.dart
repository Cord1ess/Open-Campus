// Selection simulator engine — pure logic, no Flutter imports (so it's fully
// unit-testable).
//
// Given the courses a student wants to take and the sections available for each
// (from the catalog), it finds the best conflict-free combinations — one section
// per course — by the student's stated preferences:
//   - preferred faculty per course (ranked),
//   - preferred time windows (e.g. "no class before 09:00"),
//   - compactness / fewest days on campus,
//   - hard-avoided day+time blocks.
//
// Each result says which preferences it doesn't meet. When no conflict-free
// combination exists, the closest ones with a clash are returned, marked as such.

import 'dart:math' as math;

import 'section_catalog_model.dart';

/// A hard block the student is unavailable for (e.g. a job, commute). Any
/// section touching this day within [startMin, endMin) is disallowed outright.
class AvoidBlock {
  final String day;
  final int startMin; // minutes since midnight
  final int endMin;
  const AvoidBlock(
      {required this.day, required this.startMin, required this.endMin});

  bool blocks(ScheduleSlot slot) {
    if (slot.day != day) return false;
    final s = slot.startMin, e = slot.endMin;
    if (s == null || e == null) return false;
    return s < endMin && startMin < e;
  }
}

/// A soft "prefer classes within this window" rule. Sections with any slot
/// outside [earliestMin, latestMin) are penalized (not excluded).
class TimeWindow {
  final int earliestMin; // no class should START before this
  final int latestMin; // no class should END after this
  const TimeWindow({this.earliestMin = 0, this.latestMin = 24 * 60});

  /// How many of a section's slots fall outside the preferred window.
  int violations(CatalogSection s) {
    var n = 0;
    for (final slot in s.schedule) {
      final st = slot.startMin, en = slot.endMin;
      if (st == null || en == null) continue;
      if (st < earliestMin || en > latestMin) n++;
    }
    return n;
  }
}

/// What the student wants for ONE course they're taking.
class CoursePreference {
  final String formalCode;
  final CatalogCourse course;

  /// Faculty codes in priority order (most-wanted first). Empty = no preference.
  final List<String> preferredFacultyCodes;

  const CoursePreference({
    required this.formalCode,
    required this.course,
    this.preferredFacultyCodes = const [],
  });

  /// Rank of a section's faculty in this preference (0 = top choice). Returns
  /// null if the faculty isn't in the preferred list (or no preference set).
  int? facultyRank(CatalogSection s) {
    if (preferredFacultyCodes.isEmpty) return null;
    final i = preferredFacultyCodes.indexOf(s.facultyCode ?? '');
    return i < 0 ? null : i;
  }
}

/// The knobs that shape ranking, with sensible defaults.
class SimulatorPreferences {
  final TimeWindow? timeWindow;
  final List<AvoidBlock> avoid;

  /// Prefer schedules that use fewer distinct days on campus.
  final bool preferFewerDays;

  /// Relative weights (higher = matters more). Faculty preference usually
  /// dominates because it's the whole point of the section race.
  final double wFacultyMiss; // per rank-weighted faculty miss
  final double wTimeWindow; // per slot outside the preferred window
  final double wDaysOnCampus; // per distinct day used

  const SimulatorPreferences({
    this.timeWindow,
    this.avoid = const [],
    this.preferFewerDays = true,
    this.wFacultyMiss = 100.0,
    this.wTimeWindow = 8.0,
    this.wDaysOnCampus = 3.0,
  });
}

/// One picked section within a combination, plus why it did/didn't match.
class PickedSection {
  final String formalCode;

  /// Human-readable course name (for display); falls back to the code.
  final String? courseName;
  final CatalogSection section;

  /// Position of the faculty in the student's list (0 = top choice). Null if
  /// they aren't on it or there is no list.
  final int? facultyRank;

  /// True if this course had a faculty preference but this section matched none.
  final bool facultyMissed;

  const PickedSection({
    required this.formalCode,
    this.courseName,
    required this.section,
    required this.facultyRank,
    required this.facultyMissed,
  });
}

/// A full candidate schedule: one section per course, scored and explained.
class ScheduleCandidate {
  final List<PickedSection> picks;
  final double score; // lower is better (0 = perfect)
  final bool conflictFree;

  /// The preferences this schedule doesn't meet, as readable sentences. Empty for
  /// a perfect schedule.
  final List<String> sacrifices;

  /// Distinct days this schedule requires on campus, in week order.
  final List<String> daysOnCampus;

  const ScheduleCandidate({
    required this.picks,
    required this.score,
    required this.conflictFree,
    required this.sacrifices,
    required this.daysOnCampus,
  });

  bool get isPerfect => conflictFree && sacrifices.isEmpty;
}

/// Finds the best schedules. See [build].
class SimulatorEngine {
  final List<CoursePreference> wanted;
  final SimulatorPreferences prefs;

  SimulatorEngine({required this.wanted, required this.prefs});

  /// The [limit] best schedules, best (lowest score) first.
  ///
  /// Exact unless a very large input hits [_Search.maxVisits], in which case it
  /// is the best found until then. Schedules with identical class times count as
  /// one, represented by its best-scoring sections.
  List<ScheduleCandidate> build({int limit = 20}) {
    final dayBits = <String, int>{};
    final courses = [
      for (final (i, w) in wanted.indexed) _Course(i, _options(w, dayBits)),
    ];
    var results = _Search(courses, prefs, limit, clashPenalty: null).run();
    if (results.isEmpty) {
      results =
          _Search(courses, prefs, limit, clashPenalty: _clashPenalty).run();
    }
    return [for (final picked in results) _explain(picked)];
  }

  /// Per pair of clashing sections: worse than any missed preference.
  double get _clashPenalty => prefs.wFacultyMiss * 50;

  /// The usable sections of [w], cheapest first, one per distinct set of class
  /// times.
  List<_Option> _options(CoursePreference w, Map<String, int> dayBits) {
    final byTimes = <String, _Option>{};
    for (final s in w.course.sections) {
      if (_hitsAvoid(s)) continue;
      final slots = [
        for (final slot in s.schedule)
          _slot(dayBits.putIfAbsent(slot.day, () => dayBits.length), slot),
      ]..sort((a, b) => a.day != b.day ? a.day - b.day : a.start - b.start);
      final option = _Option(s, _sectionCost(w, s), slots);
      final times = slots.join();
      final current = byTimes[times];
      if (current == null || option.cost < current.cost) {
        byTimes[times] = option;
      }
    }
    return byTimes.values.toList()..sort((a, b) => a.cost.compareTo(b.cost));
  }

  /// A time that can't be read might be any time, so it covers the whole day
  /// (as in [ScheduleSlot.conflictsWith]).
  static _Slot _slot(int day, ScheduleSlot slot) {
    final start = slot.startMin, end = slot.endMin;
    return start == null || end == null
        ? (day: day, start: -1, end: 24 * 60 + 1)
        : (day: day, start: start, end: end);
  }

  bool _hitsAvoid(CatalogSection s) =>
      s.schedule.any((slot) => prefs.avoid.any((block) => block.blocks(slot)));

  /// Cost of choosing [s] for course [w], on its own.
  double _sectionCost(CoursePreference w, CatalogSection s) {
    final preferred = w.preferredFacultyCodes.length;
    return (preferred == 0
            ? 0.0
            : prefs.wFacultyMiss * (w.facultyRank(s) ?? preferred + 1)) +
        prefs.wTimeWindow * (prefs.timeWindow?.violations(s) ?? 0);
  }

  ScheduleCandidate _explain(List<CatalogSection?> sections) {
    final picks = <PickedSection>[];
    final sacrifices = <String>[];
    var score = 0.0;

    for (final (i, w) in wanted.indexed) {
      final s = sections[i];
      final label = _label(w);
      if (s == null) {
        sacrifices.add(w.course.sections.isEmpty
            ? '$label has no sections on offer.'
            : 'Every section of $label falls in a time you blocked.');
        score += _unscheduledPenalty(prefs);
        picks.add(PickedSection(
            formalCode: w.formalCode,
            courseName: w.course.name,
            section: const CatalogSection(),
            facultyRank: null,
            facultyMissed: true));
        continue;
      }

      score += _sectionCost(w, s);
      final rank = w.facultyRank(s);
      final missed = w.preferredFacultyCodes.isNotEmpty && rank == null;
      final faculty = s.facultyName ?? s.facultyCode;
      if (missed) {
        sacrifices.add(faculty == null
            ? 'For $label, the faculty of this section isn’t announced yet.'
            : 'For $label, this uses $faculty, who isn’t one of your '
                'preferred faculty.');
      } else if (rank != null && rank > 0) {
        final ordinal =
            switch (rank) { 1 => '2nd', 2 => '3rd', _ => '${rank + 1}th' };
        sacrifices.add('For $label, this uses your $ordinal choice'
            '${faculty == null ? '' : ', $faculty'}.');
      }
      if ((prefs.timeWindow?.violations(s) ?? 0) > 0) {
        sacrifices.add('For $label, '
            '${s.section == null ? 'this section' : 'section ${s.section}'} '
            'falls outside your preferred hours.');
      }
      picks.add(PickedSection(
          formalCode: w.formalCode,
          courseName: w.course.name,
          section: s,
          facultyRank: rank,
          facultyMissed: missed));
    }

    var conflictFree = true;
    for (var i = 0; i < sections.length; i++) {
      for (var j = i + 1; j < sections.length; j++) {
        final a = sections[i], b = sections[j];
        if (a == null || b == null || !a.conflictsWith(b)) continue;
        conflictFree = false;
        score += _clashPenalty;
        sacrifices.add('${_label(wanted[i])} and ${_label(wanted[j])} '
            '${_overlapIsCertain(a, b) ? 'overlap in time.' : 'may overlap: not all of their times are known.'}');
      }
    }

    final days = {
      for (final s in sections.nonNulls)
        for (final slot in s.schedule) slot.day,
    }.toList()
      ..sort((a, b) => weekdayRank(a).compareTo(weekdayRank(b)));
    if (prefs.preferFewerDays) score += prefs.wDaysOnCampus * days.length;

    return ScheduleCandidate(
      picks: picks,
      score: score,
      conflictFree: conflictFree,
      sacrifices: sacrifices,
      daysOnCampus: days,
    );
  }

  static String _label(CoursePreference w) => w.course.name ?? w.formalCode;

  static bool _overlapIsCertain(CatalogSection a, CatalogSection b) =>
      a.schedule.any((x) => b.schedule.any(
          (y) => x.hasValidTimes && y.hasValidTimes && x.conflictsWith(y)));
}

/// A course that couldn't be scheduled at all weighs more than any faculty miss.
double _unscheduledPenalty(SimulatorPreferences prefs) =>
    prefs.wFacultyMiss * 10;

typedef _Slot = ({int day, int start, int end});

class _Option {
  _Option(this.section, this.cost, this.slots)
      : days = slots.fold(0, (bits, slot) => bits | 1 << slot.day);

  final CatalogSection section;
  final double cost;
  final List<_Slot> slots;

  /// The days it meets, as a bit set.
  final int days;

  bool clashesWith(_Option other) {
    if (days & other.days == 0) return false;
    for (final a in slots) {
      for (final b in other.slots) {
        if (a.day == b.day && a.start < b.end && b.start < a.end) return true;
      }
    }
    return false;
  }
}

class _Course {
  _Course(this.index, this.options)
      : dayPatterns = {for (final o in options) o.days}.toList();

  /// Position in the student's list.
  final int index;
  final List<_Option> options;
  final List<int> dayPatterns;
}

/// Branch and bound over one option per course: a partial schedule is dropped as
/// soon as it can't beat the [limit] best complete ones, whatever is added.
class _Search {
  _Search(List<_Course> courses, this.prefs, this.limit,
      {required this.clashPenalty})
      : courseCount = courses.length,
        // Fewest options first keeps the tree narrow at the top.
        order = courses.where((c) => c.options.isNotEmpty).toList()
          ..sort((a, b) => a.options.length - b.options.length),
        unscheduled = courses.where((c) => c.options.isEmpty).length {
    for (var i = order.length - 1; i >= 0; i--) {
      cheapestRest[i] = cheapestRest[i + 1] + order[i].options.first.cost;
    }
  }

  /// Bounds the time a pathological input can take.
  static const maxVisits = 200000;

  final SimulatorPreferences prefs;
  final int limit;

  /// Null = clashes aren't allowed at all.
  final double? clashPenalty;

  final int courseCount;
  final List<_Course> order;
  final int unscheduled;

  /// Minimum cost of the courses from a given position on.
  late final List<double> cheapestRest = List.filled(order.length + 1, 0);

  late final double _dayCost = prefs.preferFewerDays ? prefs.wDaysOnCampus : 0;
  late final List<_Option?> _chosen = List.filled(order.length, null);
  final _best = <({double score, List<CatalogSection?> sections})>[];
  int _visits = 0;

  /// The sections picked per course, best schedule first.
  List<List<CatalogSection?>> run() {
    if (limit <= 0) return const [];
    _extend(0, unscheduled * _unscheduledPenalty(prefs), 0);
    return [for (final b in _best) b.sections];
  }

  void _extend(int depth, double cost, int days) {
    if (_visits >= maxVisits) return;
    _visits++;
    if (depth == order.length) {
      _record(cost + _dayCost * _count(days));
      return;
    }
    for (final option in order[depth].options) {
      final total = cost + option.cost;
      final onDays = days | option.days;
      // Options are sorted by cost, so the rest can't do better either.
      if (!_canImprove(total + cheapestRest[depth + 1])) break;
      if (!_canImprove(total +
          cheapestRest[depth + 1] +
          _dayCost * _minDays(depth + 1, onDays))) {
        continue;
      }

      var clashes = 0;
      for (var i = 0; i < depth; i++) {
        if (_chosen[i]!.clashesWith(option)) clashes++;
        if (clashes > 0 && clashPenalty == null) break;
      }
      if (clashes > 0 && clashPenalty == null) continue;

      _chosen[depth] = option;
      _extend(depth + 1, total + clashes * (clashPenalty ?? 0), onDays);
    }
  }

  bool _canImprove(double bound) =>
      _best.length < limit || bound < _best.last.score;

  /// Fewest days on campus once the courses from [depth] on are added.
  int _minDays(int depth, int days) {
    if (_dayCost <= 0) return 0;
    var extra = 0;
    for (var i = depth; i < order.length; i++) {
      var fewest = 32;
      for (final pattern in order[i].dayPatterns) {
        fewest = math.min(fewest, _count(pattern & ~days));
        if (fewest == 0) break;
      }
      extra = math.max(extra, fewest);
    }
    return _count(days) + extra;
  }

  void _record(double score) {
    if (!_canImprove(score)) return;
    final sections = List<CatalogSection?>.filled(courseCount, null);
    for (final (i, course) in order.indexed) {
      sections[course.index] = _chosen[i]!.section;
    }
    var at = _best.length;
    while (at > 0 && _best[at - 1].score > score) {
      at--;
    }
    _best.insert(at, (score: score, sections: sections));
    if (_best.length > limit) _best.removeLast();
  }

  static int _count(int bits) {
    var n = 0;
    for (; bits != 0; bits &= bits - 1) {
      n++;
    }
    return n;
  }
}
