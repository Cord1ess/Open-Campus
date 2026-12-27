import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../academics/advising_model.dart';
import '../dashboard/dashboard_controller.dart';
import 'section_catalog_model.dart';
import 'simulator_engine.dart';

/// What the student would like of a suggested week.
class PlannerWishes {
  /// Teachers by course code, the favourite first.
  final Map<String, List<String>> teachers;

  /// Minutes since midnight.
  final int? notBefore;
  final int? notAfter;
  final Set<String> freeDays;
  final bool fewDays;
  const PlannerWishes({
    this.teachers = const {},
    this.notBefore,
    this.notAfter,
    this.freeDays = const {},
    this.fewDays = true,
  });
}

/// A course someone wants sections of.
typedef WantedCourse = ({String code, String? title});

/// A week being put together: the courses wanted and the section picked of each.
class Plan {
  final List<CatalogCourse> courses;

  /// The names of courses that were wanted too, but have no sections in the list.
  final List<String> missing;

  /// By course code.
  final Map<String, CatalogSection> picks;
  final PlannerWishes wishes;

  /// Suggested weeks, and which of them [picks] is. Empty when the student
  /// picked for themselves.
  final List<ScheduleCandidate> suggestions;
  final int shown;
  const Plan({
    this.courses = const [],
    this.missing = const [],
    this.picks = const {},
    this.wishes = const PlannerWishes(),
    this.suggestions = const [],
    this.shown = 0,
  });

  ScheduleCandidate? get suggestion =>
      suggestions.isEmpty ? null : suggestions[shown];

  double get credits => [
        for (final c in courses)
          if (picks.containsKey(c.formalCode)) c.credits ?? 0,
      ].fold(0, (sum, c) => sum + c);

  List<String> get days => {
        for (final s in picks.values) ...s.days,
      }.toList()
        ..sort((a, b) => weekdayRank(a).compareTo(weekdayRank(b)));

  /// The other courses whose picked section overlaps with [section] of
  /// [course].
  List<CatalogCourse> clashes(CatalogCourse course, CatalogSection section) => [
        for (final other in courses)
          if (other.formalCode != course.formalCode)
            if (picks[other.formalCode] case final pick?
                when pick.conflictsWith(section))
              other,
      ];

  /// The courses whose picked sections overlap.
  List<CatalogCourse> get clashing => [
        for (final c in courses)
          if (picks[c.formalCode] case final pick?
              when clashes(c, pick).isNotEmpty)
            c,
      ];
}

/// The plan of this session. It starts with the courses the student chose in
/// pre-advising.
final plannerProvider = StateNotifierProvider<Planner, Plan>((ref) {
  ref.watch(sessionEpochProvider);
  final planner = Planner();
  void seed() {
    final catalog = ref.read(sectionCatalogProvider).dataOrNull;
    final advising = ref.read(advisingProvider).dataOrNull;
    if (catalog == null) return;
    planner.seed(catalog, [
      for (final c in advising?.taken ?? const <OfferedCourse>[])
        if (c.code case final code?) (code: code, title: c.title),
    ]);
  }

  ref.listen(sectionCatalogProvider, (_, __) => seed());
  ref.listen(advisingProvider, (_, __) => seed());
  seed();
  return planner;
});

class Planner extends StateNotifier<Plan> {
  Planner() : super(const Plan());

  /// Once the student changed the list, it is theirs.
  bool _touched = false;

  /// What [want] asked for before the list of sections was there.
  List<WantedCourse>? _wanted;

  /// Starts with [courses], unless there is a list already.
  void seed(SectionCatalogData catalog, List<WantedCourse> courses) {
    if (_wanted case final wanted?) return want(wanted, catalog);
    if (_touched || courses.isEmpty) return;
    want(courses, catalog);
  }

  /// Makes [courses] the list. Sections already picked for one of them stay.
  void want(List<WantedCourse> courses, SectionCatalogData? catalog) {
    _touched = true;
    _wanted = catalog == null ? courses : null;
    if (catalog == null) return;
    final found = <String, CatalogCourse>{};
    final missing = <String>[];
    for (final (:code, :title) in courses) {
      final course = catalog.courseByCode(code);
      if (course == null) {
        missing.add(title ?? code);
      } else {
        found[course.formalCode] = course;
      }
    }
    _set(
      courses: found.values.toList(),
      missing: missing,
      picks: {
        for (final e in state.picks.entries)
          if (found.containsKey(e.key)) e.key: e.value,
      },
    );
  }

  void _set({
    List<CatalogCourse>? courses,
    List<String>? missing,
    Map<String, CatalogSection>? picks,
    PlannerWishes? wishes,
    List<ScheduleCandidate> suggestions = const [],
    int shown = 0,
  }) {
    _touched = true;
    state = Plan(
      courses: courses ?? state.courses,
      missing: missing ?? state.missing,
      picks: picks ?? state.picks,
      wishes: wishes ?? state.wishes,
      suggestions: suggestions,
      shown: shown,
    );
  }

  void toggleCourse(CatalogCourse course) {
    final code = course.formalCode;
    if (state.courses.any((c) => c.formalCode == code)) {
      _set(
        courses: [
          for (final c in state.courses)
            if (c.formalCode != code) c,
        ],
        picks: {...state.picks}..remove(code),
      );
    } else {
      _set(courses: [...state.courses, course]);
    }
  }

  /// Picks [section] for [course], or drops it when it was picked.
  void pick(CatalogCourse course, CatalogSection section) {
    final code = course.formalCode;
    _set(
      picks: identical(state.picks[code], section)
          ? ({...state.picks}..remove(code))
          : {...state.picks, code: section},
    );
  }

  /// Looks for the weeks that suit [wishes] best and shows the first. False when
  /// there is none.
  bool suggest(PlannerWishes wishes) {
    final found = SimulatorEngine(
      wanted: [
        for (final c in state.courses)
          CoursePreference(
            formalCode: c.formalCode,
            course: c,
            preferredFacultyCodes: wishes.teachers[c.formalCode] ?? const [],
          ),
      ],
      prefs: SimulatorPreferences(
        preferFewerDays: wishes.fewDays,
        timeWindow: wishes.notBefore == null && wishes.notAfter == null
            ? null
            : TimeWindow(
                earliestMin: wishes.notBefore ?? 0,
                latestMin: wishes.notAfter ?? 24 * 60,
              ),
        avoid: [
          for (final day in wishes.freeDays)
            AvoidBlock(day: day, startMin: 0, endMin: 24 * 60),
        ],
      ),
    ).build(limit: 12).where((s) => _picksOf(s).isNotEmpty).toList();
    _set(
      wishes: wishes,
      picks: found.isEmpty ? null : _picksOf(found.first),
      suggestions: found,
    );
    return found.isNotEmpty;
  }

  void show(int suggestion) => _set(
        picks: _picksOf(state.suggestions[suggestion]),
        suggestions: state.suggestions,
        shown: suggestion,
      );

  static Map<String, CatalogSection> _picksOf(ScheduleCandidate s) => {
        for (final p in s.picks)
          // A course that couldn't be placed comes with an empty section.
          if (p.section.section != null || p.section.schedule.isNotEmpty)
            p.formalCode: p.section,
      };
}
