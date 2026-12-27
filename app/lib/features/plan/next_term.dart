import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../../core/domain/course_code.dart';
import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../academics/advising_model.dart';
import '../academics/course_history_model.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../finance/bill_model.dart';
import 'exam_clashes.dart';
import 'transcript.dart';

/// Where a course for next trimester comes from.
enum CourseSource {
  /// Chosen in UCAM's pre-advising.
  chosen,

  /// Also on UCAM's list.
  offered,

  /// Taken before, with a grade that could be better or none. UCAM's list doesn't
  /// have these.
  retake,
}

/// A course the student could take next trimester.
class PlannedCourse {
  final String code;
  final String? title;
  final double credit;
  final CourseSource source;
  final bool mandatory;

  /// How often it was taken so far; it decides the price.
  final int timesTaken;

  /// Of the last time.
  final String? lastGrade;
  const PlannedCourse({
    required this.code,
    this.title,
    this.credit = 0,
    required this.source,
    this.mandatory = false,
    this.timesTaken = 0,
    this.lastGrade,
  });

  String get key => normalizeCourseCode(code);

  FeeCourse get fee => FeeCourse(
        credit,
        firstRetake: timesTaken == 1,
        waivable: timesTaken == 0 && !isProjectCourse(title),
      );

  double cost(double perCredit) =>
      perCredit * credit * (timesTaken == 1 ? 0.5 : 1);

  /// Why it costs what it does, unless it is the first time.
  String? get priceNote => switch (timesTaken) {
        0 => null,
        1 => 'second time, half price',
        _ => 'taken $timesTaken times, full price',
      };

  /// Labs and projects have no exam in the routines.
  bool get isWithoutExam =>
      isProjectCourse(title) || _lab.hasMatch(title ?? '');
  static final _lab = RegExp(r'\blab(oratory)?\b', caseSensitive: false);
}

/// Below a B.
const _worthRetaking = 3.0;

/// The courses to choose from, by normalized code.
class NextTerm {
  final Map<String, PlannedCourse> courses;
  const NextTerm(this.courses);

  factory NextTerm.of(AdvisingData offer, Transcript? transcript) {
    final courses = <String, PlannedCourse>{};
    void add(PlannedCourse c) {
      if (c.key.isNotEmpty) courses.putIfAbsent(c.key, () => c);
    }

    PlannedCourse planned(OfferedCourse c, CourseSource source) {
      final code = c.code ?? '';
      return PlannedCourse(
        code: code,
        title: c.title,
        credit: c.credit ?? 0,
        source: source,
        mandatory: c.mandatory,
        timesTaken: transcript?.attempts(normalizeCourseCode(code)) ?? 0,
      );
    }

    for (final c in offer.taken) {
      final course = planned(c, CourseSource.chosen);
      // Until pre-advising opens, UCAM lists this trimester's courses as taken.
      if (!(transcript?.isOfNow(course.key) ?? false)) add(course);
    }
    for (final c in offer.offered) {
      final course = planned(c, CourseSource.offered);
      if (!(transcript?.isRunning(course.key) ?? false)) add(course);
    }
    if (transcript != null) {
      final again = [
        ...transcript.withdrawn,
        ...transcript.counted.where((c) => c.point! < _worthRetaking).toList()
          ..sort((a, b) => a.point!.compareTo(b.point!)),
      ];
      for (final HistoryCourse c in again) {
        final key = normalizeCourseCode(c.courseCode!);
        if (transcript.isRunning(key)) continue;
        add(PlannedCourse(
          code: c.courseCode!,
          title: c.courseName,
          credit: c.credit ?? 0,
          source: CourseSource.retake,
          timesTaken: transcript.attempts(key),
          lastGrade: c.grade,
        ));
      }
    }
    return NextTerm(courses);
  }

  Iterable<PlannedCourse> from(CourseSource source) =>
      courses.values.where((c) => c.source == source);

  /// Whether UCAM has courses to choose from.
  bool get isOpen => courses.values.any((c) => c.source != CourseSource.retake);
}

final transcriptProvider = Provider<Transcript?>(
    (ref) => switch (ref.watch(courseHistoryProvider).dataOrNull) {
          final history? => Transcript(history),
          null => null,
        });

final nextTermProvider = Provider<NextTerm>((ref) => NextTerm.of(
    ref.watch(advisingProvider).dataOrNull ?? const AdvisingData(),
    ref.watch(transcriptProvider)));

/// What the student ticked, on every page. Null until they change what they chose
/// in pre-advising.
final _ticksProvider = StateProvider<Set<String>?>((ref) {
  ref.watch(sessionEpochProvider);
  return null;
});

/// The courses picked for next trimester.
final pickedCoursesProvider = Provider<List<PlannedCourse>>((ref) {
  final next = ref.watch(nextTermProvider);
  final ticks = ref.watch(_ticksProvider);
  return [
    for (final c in next.courses.values)
      if (ticks?.contains(c.key) ?? c.source == CourseSource.chosen) c,
  ];
});

extension PickCourses on WidgetRef {
  void togglePicked(PlannedCourse course) {
    final keys = {for (final c in read(pickedCoursesProvider)) c.key};
    if (!keys.remove(course.key)) keys.add(course.key);
    read(_ticksProvider.notifier).state = keys;
  }
}

/// The trimester being planned, as [termCode]. Null until the home data is there.
final plannedTermProvider = Provider<int?>((ref) {
  final home = ref.watch(homeProvider).dataOrNull;
  if (home == null) return null;
  final now = termCode(home.currentTerm?.code ?? home.currentTerm?.name);
  final next = [
    for (final t in home.nextTerms)
      if (termCode(t.code ?? t.name) case final code when code > now) code,
  ];
  if (next.isNotEmpty) return next.reduce(math.min);
  if (termName(now) == null) return null;
  return now % 10 == 3 ? now + 8 : now + 1;
});

/// The exams of the trimester being planned.
final examPlanProvider = Provider.autoDispose<AsyncValue<ExamPlan>>((ref) {
  final term = ref.watch(plannedTermProvider);
  final mine = ref.watch(nextTermProvider).courses.keys;
  return ref
      .watch(examSlotsProvider)
      .whenData((data) => ExamPlan.of(data, term, mine: mine));
});

// --- Money ------------------------------------------------------------------

/// The tuition waivers UIU gives.
const waiverShares = [0.0, 0.2, 0.25, 0.5, 1.0];

/// The waiver the student counts on. Null until they say.
final chosenWaiverProvider = StateProvider<double?>((ref) {
  ref.watch(sessionEpochProvider);
  return null;
});

/// The share of the tuition waived this trimester, or in the one before: UIU
/// enters waivers weeks after the fees.
final _usualWaiverProvider = Provider<double>((ref) {
  final bill = ref.watch(billProvider).dataOrNull;
  final transcript = ref.watch(transcriptProvider);
  final titles = ref.watch(courseTitlesProvider);
  for (final f in bill?.fees.take(2) ?? const Iterable<Never>.empty()) {
    if (f.waived <= 0) continue;
    // Courses taken for the second time are known by their discount.
    bool uncovered(String key) =>
        isProjectCourse(titles[key]) ||
        (transcript?.attempts(key, before: termCode(f.term)) ?? 0) > 1;
    final rest = [
      for (final MapEntry(key: code, value: c) in f.courses.entries)
        if (uncovered(normalizeCourseCode(code))) c
    ].fold(0.0, (sum, c) => sum + c);
    final covered =
        f.tuition - 2 * f.retakeDiscount - rest * (f.perCredit ?? 0);
    if (covered <= 0) continue;
    final share = f.waived / covered;
    return waiverShares
        .reduce((a, b) => (share - b).abs() < (share - a).abs() ? b : a);
  }
  return 0;
});

final waiverProvider = Provider<double>((ref) =>
    ref.watch(chosenWaiverProvider) ?? ref.watch(_usualWaiverProvider));

/// What a credit and a trimester cost, from the student's own bill if there is one.
typedef Prices = ({double perCredit, double trimesterFee});

Prices pricesOf(BillData bill) {
  final fees = bill.pricedFees;
  return (
    perCredit: fees?.perCredit ?? usualPerCredit,
    trimesterFee:
        (fees?.trimesterFee ?? 0) > 0 ? fees!.trimesterFee : usualTrimesterFee,
  );
}

/// Null until the bill is there or while nothing is picked.
final nextCostProvider = Provider<FeeEstimate?>((ref) {
  final bill = ref.watch(billProvider).dataOrNull;
  final picked = ref.watch(pickedCoursesProvider);
  if (bill == null || picked.isEmpty) return null;
  final prices = pricesOf(bill);
  return FeeEstimate.of(
    [for (final c in picked) c.fee],
    perCredit: prices.perCredit,
    trimesterFee: prices.trimesterFee,
    waiver: ref.watch(waiverProvider),
  );
});
