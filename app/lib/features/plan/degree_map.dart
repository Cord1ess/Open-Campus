import 'dart:math' as math;

import '../../core/domain/course_code.dart';
import '../academics/course_history_model.dart';
import 'course_equivalents.dart';
import 'curriculum.dart';
import 'prerequisites.dart';
import 'transcript.dart';

enum CourseState {
  done('Done'),
  running('This trimester'),
  open('Open to take'),

  /// Once the courses of this trimester are passed.
  soon('After this trimester'),
  locked('Not yet');

  final String label;
  const CourseState(this.label);

  bool get isTaken => this == done || this == running;

  /// Whether it can be taken next trimester, if this one goes well.
  bool get isNext => this == open || this == soon;
}

/// A course of the curriculum and where the student is with it.
class MapCourse {
  /// As the curriculum writes it.
  final String code;
  final CourseState state;

  /// How the student took it last. Null if never.
  final HistoryCourse? taken;
  final MissingBefore? missing;
  const MapCourse(this.code, this.state, {this.taken, this.missing});

  String get key => normalizeCourseCode(taken?.courseCode ?? code);
  String get title => curriculumTitles[code] ?? taken?.courseName ?? code;
  double? get credit => taken?.credit ?? curriculumCredits(code);

  /// Taken and not passed, and not being taken again.
  bool get isFailed => taken != null && !state.isTaken;
}

/// A group of the curriculum with what is done of it.
class MapGroup {
  final CourseGroup group;

  /// Taken ones first where some have to be chosen.
  final List<MapCourse> courses;
  const MapGroup(this.group, this.courses);

  String get name => group.name;
  int get needed => group.choose ?? courses.length;
  Iterable<MapCourse> get taken => courses.where((c) => c.state.isTaken);
  int count(CourseState state) => courses.where((c) => c.state == state).length;

  /// One state for each course it takes. What is still to be chosen counts as
  /// open if one can be taken now.
  List<CourseState> get slots {
    if (group.choose == null) return [for (final c in courses) c.state];
    final states = [for (final c in taken) c.state];
    final rest = [CourseState.open, CourseState.soon]
            .where((s) => count(s) > 0)
            .firstOrNull ??
        CourseState.locked;
    return [
      ...states.take(needed),
      for (var i = states.length; i < needed; i++) rest,
    ];
  }
}

/// An area of electives and how far the student is with it.
class MapMajor {
  final Major major;

  /// Those every student of the major takes, and those to choose from.
  final List<MapCourse> required, optional;
  const MapMajor(this.major, this.required, this.optional);

  List<MapCourse> get courses => [...required, ...optional];

  /// How many of the courses the major needs are taken.
  int get taken =>
      required.where((c) => c.state.isTaken).length +
      math.min(optional.where((c) => c.state.isTaken).length,
          major.needs - major.required);
}

/// A course to take next and how many required ones wait for it.
typedef NextCourse = ({MapCourse course, int waiting});

/// The whole degree: what is done, what runs, what is open and what isn't yet.
class DegreeMap {
  final Curriculum curriculum;
  final List<MapGroup> groups;
  final List<MapMajor> majors;

  /// Majors of the newer curriculum that are open to the student as well.
  final List<MapMajor> newerMajors;

  /// Passed courses that have no place in the curriculum.
  final List<HistoryCourse> others;

  /// The required courses that can be taken next, those the most wait for first.
  final List<NextCourse> next;

  /// How many trimesters the required courses take because some have to wait for
  /// others, whatever the credits.
  final int trimestersInOrder;
  const DegreeMap._(this.curriculum, this.groups, this.majors, this.newerMajors,
      this.others, this.next, this.trimestersInOrder);

  Iterable<MapCourse> get _all => groups.expand((g) => g.courses);

  /// How many courses the student is taking now.
  int get running => _all.where((c) => c.state == CourseState.running).length;

  /// The parts of the final project that aren't taken yet.
  Iterable<MapCourse> get project =>
      groups.where((g) => g.group.isProject).expand((g) => g.courses
          .where((c) => !c.state.isTaken)
          .take(math.max(0, g.needed - g.taken.length)));

  factory DegreeMap.of(Curriculum curriculum, Transcript transcript) {
    final used = <String>{};
    final prerequisites = curriculum.prerequisites;
    final groups = [
      for (final g in curriculum.groups)
        _group(g, prerequisites, transcript, used),
    ];
    final electives = {
      for (final g in groups)
        if (g.name == electiveGroup)
          for (final c in g.courses) c.code: c,
    };

    final required = {
      for (final g in groups)
        if (g.group.choose == null)
          for (final c in g.courses)
            if (!c.state.isTaken) normalizeCourseCode(c.code): c,
    };
    int waitingFor(String key) {
      final found = <String>{};
      void follow(String key) {
        for (final other in required.keys) {
          if (!found.contains(other) &&
              prerequisites.before(other).contains(key)) {
            found.add(other);
            follow(other);
          }
        }
      }

      follow(key);
      return found.length;
    }

    final next = [
      for (final MapEntry(:key, value: course) in required.entries)
        if (course.state.isNext) (course: course, waiting: waitingFor(key)),
    ];
    final order = {for (final (i, n) in next.indexed) n: i};
    next.sort((a, b) => a.waiting != b.waiting
        ? b.waiting.compareTo(a.waiting)
        : order[a]!.compareTo(order[b]!));

    final depths = <String, int>{};
    int depth(String key) => depths[key] ??= 1 +
        prerequisites
            .before(key)
            .where(required.containsKey)
            .map(depth)
            .fold(0, math.max);

    // Counted elsewhere, a course isn't an elective any more.
    List<MapCourse> chosen(Iterable<String> codes) => [
          for (final code in codes)
            if (electives[code] case final course?) course,
        ];
    List<MapMajor> majors(List<Major> of) => [
          for (final m in of)
            MapMajor(m, chosen(m.courses.take(m.required)),
                chosen(m.courses.skip(m.required))),
        ];

    return DegreeMap._(
      curriculum,
      groups,
      majors(curriculum.majors),
      majors(curriculum.newerMajors),
      [
        for (final c in transcript.counted)
          if (c.point! > 0 &&
              !used.contains(normalizeCourseCode(c.courseCode!)))
            c,
      ],
      next,
      required.keys.map(depth).fold(0, math.max),
    );
  }

  /// Marks the courses it takes as [used], so that none counts twice.
  static MapGroup _group(CourseGroup group, Prerequisites prerequisites,
      Transcript transcript, Set<String> used) {
    final courses = <MapCourse>[];
    // One course can be listed under two of its codes.
    final here = <String>{};
    for (final code in group.courses) {
      final course = _course(code, prerequisites, transcript, used);
      if (course == null) continue;
      if (course.state.isTaken && !here.add(course.key)) continue;
      courses.add(course);
    }
    final choose = group.choose;
    if (choose == null) {
      used.addAll([
        for (final c in courses)
          if (c.state.isTaken) c.key
      ]);
      return MapGroup(group, courses);
    }
    // Passed before running, and no more than count here; further electives are
    // electives too.
    final taken = [
      ...courses.where((c) => c.state == CourseState.done),
      ...courses.where((c) => c.state == CourseState.running),
    ];
    final counted = group.name == electiveGroup ? taken : taken.take(choose);
    used.addAll([for (final c in counted) c.key]);
    return MapGroup(group, [
      ...counted,
      for (final c in courses)
        if (!c.state.isTaken) c,
    ]);
  }

  /// Null if another group has it already.
  static MapCourse? _course(String code, Prerequisites prerequisites,
      Transcript transcript, Set<String> used) {
    final keys = codesOf(code);
    HistoryCourse? failed;
    for (final key in keys) {
      final passed = transcript.hasPassed(key);
      if (!passed && !transcript.isRunning(key)) {
        failed ??= transcript.latest(key);
        continue;
      }
      if (used.contains(key)) return null;
      return MapCourse(code, passed ? CourseState.done : CourseState.running,
          taken: passed ? transcript.latest(key) : transcript.running(key));
    }
    final missing = prerequisites.missing(keys.first, transcript);
    return MapCourse(
      code,
      missing == null
          ? CourseState.open
          : missing.credits == null &&
                  missing.courses.every(missing.running.contains)
              ? CourseState.soon
              : CourseState.locked,
      taken: failed,
      missing: missing,
    );
  }
}
