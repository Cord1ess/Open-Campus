import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../../core/domain/course_code.dart';
import '../../core/domain/grading.dart';
import '../academics/course_history_model.dart';
import '../common/course_colors.dart';
import '../courses/course_standing.dart';
import '../courses/term_courses.dart';
import '../dashboard/dashboard_controller.dart';
import 'grade_outlook.dart';
import 'next_term.dart';
import 'transcript.dart';

// What the GPA planner, its retakes and its compared plans share. It is kept in
// memory until the student signs out.

/// How the marks of a running course look so far; null without marks.
final _standingProvider = Provider.autoDispose
    .family<AsyncValue<CourseStanding?>, String>((ref, code) => ref
        .watch(marksKeyProvider(
            (course: courseKey(code), term: ref.watch(currentTermProvider))))
        .when(
          loading: AsyncLoading.new,
          error: AsyncError.new,
          data: (key) => key == null
              ? const AsyncData(null)
              : ref.watch(markCourseProvider(key)).whenData(CourseStanding.of),
        ));

final usualGradesProvider = Provider<UsualGrades>(
    (ref) => UsualGrades(ref.watch(transcriptProvider)?.counted ?? const []));

/// The grades the student expects instead of the ones filled in, by normalized
/// code. Null leaves the course out.
final expectedGradesProvider = StateProvider<Map<String, double?>>((ref) {
  ref.watch(sessionEpochProvider);
  return const {};
});

/// A course of this trimester and where it is heading.
class RunningCourse {
  final HistoryCourse course;
  final AsyncValue<CourseStanding?> marks;

  /// From its marks or else the student's usual grades. Null when neither is
  /// known, or as long as the marks load.
  final GradeRange? outlook;
  const RunningCourse(this.course, this.marks, this.outlook);

  String get key => normalizeCourseCode(course.courseCode!);
}

final runningCoursesProvider = Provider.autoDispose<List<RunningCourse>>((ref) {
  final history = ref.watch(courseHistoryProvider).dataOrNull;
  final usual = ref.watch(usualGradesProvider);
  return [
    for (final c in history?.courses ?? const <HistoryCourse>[])
      if (c.isRunning && c.courseCode != null && (c.credit ?? 0) > 0)
        if (ref.watch(_standingProvider(c.courseCode!)) case final marks)
          RunningCourse(
            c,
            marks,
            marks.isLoading
                ? null
                : marks.valueOrNull?.outlook ?? usual.of(CourseKind.of(c)),
          ),
  ];
});

/// The expected grades of the running courses, by normalized code: what the
/// student picked, or else what is likely.
final runningGradesProvider =
    Provider.autoDispose<Map<String, GradeRange?>>((ref) {
  final picked = ref.watch(expectedGradesProvider);
  return {
    for (final c in ref.watch(runningCoursesProvider))
      c.key: picked.containsKey(c.key)
          ? switch (picked[c.key]) {
              final point? => exactly(point),
              null => null,
            }
          : c.outlook,
  };
});

/// Where this trimester's GPA and the CGPA after it are heading.
typedef Outlook = ({GradeRange? term, GradeRange? cgpa});

final outlookProvider = Provider.autoDispose<Outlook>((ref) {
  final transcript = ref.watch(transcriptProvider);
  final grades = ref.watch(runningGradesProvider);
  final ranges = [
    for (final c in ref.watch(runningCoursesProvider))
      if (grades[c.key] case final range?) (c.course, range),
  ];
  if (ranges.isEmpty) return (term: null, cgpa: null);
  return (
    term: combineRanges(
        ranges,
        (points) => weightedGpa([
              for (final (c, point) in points)
                (credits: c.credit!, point: point)
            ])),
    cgpa: combineRanges(
        ranges,
        (points) => transcript
            ?.cgpaWith([for (final (c, point) in points) gradeOf(c, point)])),
  );
});

CourseGrade gradeOf(HistoryCourse c, double point) =>
    (code: c.courseCode!, credits: c.credit!, point: point);

// --- Retakes ----------------------------------------------------------------

/// An earlier course that could be taken again for a better grade.
class RetakeOption {
  final HistoryCourse course;

  /// The part of the full price it costs.
  final double priceShare;

  /// What the student usually gets.
  final double realistic;
  const RetakeOption(this.course, this.priceShare, this.realistic);

  String get key => normalizeCourseCode(course.courseCode!);
  bool get isHalfPrice => priceShare < 1;
  double cost(double perCredit) => perCredit * course.credit! * priceShare;

  /// The points it adds for its price.
  double get _worth => (realistic - course.point!) / priceShare;
}

/// Filled in until enough grades say what is usual.
const _withoutUsual = 3.0;

/// The courses below a B, the ones that help most for their price first.
final retakeOptionsProvider = Provider<List<RetakeOption>>((ref) {
  final transcript = ref.watch(transcriptProvider);
  if (transcript == null) return const [];
  final usual = ref.watch(usualGradesProvider);
  return [
    for (final c in transcript.counted)
      if (normalizeCourseCode(c.courseCode!) case final key)
        if (c.point! < worthRetaking && !transcript.isRunning(key))
          RetakeOption(c, transcript.priceShare(key),
              usual.of(CourseKind.of(c))?.likely ?? _withoutUsual),
  ]..sort((a, b) => b._worth.compareTo(a._worth));
});

/// The retakes the student looks at and the grade they expect in each, by
/// normalized code.
final pickedRetakesProvider = StateProvider<Map<String, double>>((ref) {
  ref.watch(sessionEpochProvider);
  return const {};
});

// --- Plans ------------------------------------------------------------------

/// One of the plans that are compared.
class GradePlan {
  /// Where it differs from the GPA planner, by normalized code.
  final Map<String, double?> grades;

  /// Null for a course that isn't taken again.
  final Map<String, double?> retakes;
  const GradePlan({this.grades = const {}, this.retakes = const {}});

  GradePlan withGrade(String key, double? point) =>
      GradePlan(grades: {...grades, key: point}, retakes: retakes);
  GradePlan withRetake(String key, double? point) =>
      GradePlan(grades: grades, retakes: {...retakes, key: point});
}

const maxPlans = 3;

final _changedPlansProvider = StateProvider<List<GradePlan>?>((ref) {
  ref.watch(sessionEpochProvider);
  return null;
});

/// Until the student changes one: this trimester alone, and with the retakes
/// they picked.
final comparedPlansProvider = Provider<List<GradePlan>>((ref) =>
    ref.watch(_changedPlansProvider) ??
    [
      const GradePlan(),
      GradePlan(retakes: ref.watch(pickedRetakesProvider)),
    ]);

extension ComparePlans on WidgetRef {
  void changePlan(int i, GradePlan plan) => _set([
        for (final (j, p) in read(comparedPlansProvider).indexed)
          j == i ? plan : p
      ]);

  /// Starts it as a copy of the last one.
  void addPlan() {
    final plans = read(comparedPlansProvider);
    _set([...plans, plans.last]);
  }

  void removeLastPlan() {
    final plans = read(comparedPlansProvider);
    _set(plans.sublist(0, plans.length - 1));
  }

  void _set(List<GradePlan> plans) =>
      read(_changedPlansProvider.notifier).state = plans;
}

/// What a plan comes to.
typedef PlanResult = ({
  double? cgpa,
  double? term,
  double retakenCredits,

  /// In credits at the full price.
  double paidCredits,
});

final planResultsProvider = Provider.autoDispose<List<PlanResult>>((ref) {
  final transcript = ref.watch(transcriptProvider);
  final running = ref.watch(runningCoursesProvider);
  final expected = ref.watch(runningGradesProvider);
  final options = {
    for (final o in ref.watch(retakeOptionsProvider)) o.key: o,
  };
  return [
    for (final plan in ref.watch(comparedPlansProvider))
      _result(plan, transcript, running, expected, options),
  ];
});

PlanResult _result(
  GradePlan plan,
  Transcript? transcript,
  List<RunningCourse> running,
  Map<String, GradeRange?> expected,
  Map<String, RetakeOption> options,
) {
  final now = [
    for (final c in running)
      if (plan.gradeOf(c.key, expected) case final point?)
        gradeOf(c.course, point),
  ];
  final again = [
    for (final MapEntry(:key, value: point) in plan.retakes.entries)
      if ((options[key], point) case (final option?, final point?))
        (option, point),
  ];
  double sum(double Function(RetakeOption) of) =>
      again.fold(0, (total, r) => total + of(r.$1));
  final grades = [
    ...now,
    for (final (o, point) in again) gradeOf(o.course, point)
  ];
  return (
    cgpa: grades.isEmpty ? null : transcript?.cgpaWith(grades),
    term: weightedGpa(
        [for (final g in now) (credits: g.credits, point: g.point)]),
    retakenCredits: sum((o) => o.course.credit!),
    paidCredits: sum((o) => o.cost(1)),
  );
}

extension PlanGrade on GradePlan {
  /// The grade of a running course in this plan.
  double? gradeOf(String key, Map<String, GradeRange?> expected) =>
      grades.containsKey(key) ? grades[key] : expected[key]?.likely;
}
