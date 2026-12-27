import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../../core/domain/course_code.dart';
import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../dashboard/dashboard_controller.dart';
import 'curriculum.dart';
import 'degree_map.dart';
import 'gpa_state.dart';
import 'next_term.dart';
import 'prerequisites.dart';
import 'transcript.dart';

/// The curriculum the student chose, by its credits. Null until they do.
final chosenCurriculumProvider = StateProvider<int?>((ref) {
  ref.watch(sessionEpochProvider);
  return null;
});

/// How the app came to a curriculum.
enum CurriculumSource { chosen, ucam, admission }

/// Null for other programmes than CSE.
final curriculumProvider =
    Provider<({Curriculum curriculum, CurriculumSource source})?>((ref) {
  final history = ref.watch(courseHistoryProvider).dataOrNull;
  if (history == null || !hasPrerequisites(history)) return null;
  final chosen =
      Curriculum.withCredits(ref.watch(chosenCurriculumProvider)?.toDouble());
  if (chosen != null) {
    return (curriculum: chosen, source: CurriculumSource.chosen);
  }
  final known = Curriculum.withCredits(history.degreeRequirement);
  if (known != null) return (curriculum: known, source: CurriculumSource.ucam);
  final roll = ref.watch(homeProvider.select((s) => s.dataOrNull?.roll));
  return (
    curriculum: Curriculum.admittedIn(admissionTerm(roll)),
    source: CurriculumSource.admission,
  );
});

/// Null for other programmes than CSE.
final degreeMapProvider = Provider<DegreeMap?>((ref) {
  final chosen = ref.watch(curriculumProvider);
  final transcript = ref.watch(transcriptProvider);
  return chosen == null || transcript == null
      ? null
      : DegreeMap.of(chosen.curriculum, transcript);
});

/// The credits of the whole degree: those of a curriculum the student chose, or
/// what UCAM says, or else the curriculum of their time.
final degreeCreditsProvider = Provider<double?>((ref) {
  final known = ref.watch(curriculumProvider);
  final own = known?.curriculum.credits.toDouble();
  if (known?.source == CurriculumSource.chosen) return own;
  final ucam = ref.watch(courseHistoryProvider).dataOrNull?.degreeRequirement;
  // Anything else is a placeholder.
  return ucam != null && ucam >= 60 && ucam <= 250 ? ucam : own;
});

/// The rest of the degree after this trimester, if all goes well.
class ToGraduate {
  /// Credits that are still missing for the degree.
  final double creditsLeft;

  /// Of courses that were passed and are taken again for a better grade.
  final double retakeCredits;
  final double perTerm;

  /// How many trimesters the credits alone would take, and how many it takes
  /// because courses wait for each other.
  final int byCredits, byOrder;
  final FeeEstimate cost;

  /// The last trimester (termCode). Null if the current one isn't known.
  final int? lastTerm;

  const ToGraduate._({
    required this.creditsLeft,
    required this.retakeCredits,
    required this.perTerm,
    required this.byCredits,
    required this.byOrder,
    required this.cost,
    required this.lastTerm,
  });

  int get terms => math.max(byCredits, byOrder);

  /// [degreeCredits] is what the degree takes in all, [retakes] the normalized
  /// codes of the courses to take again and [next] the next trimester. Null if
  /// UCAM doesn't say how many credits are completed.
  static ToGraduate? of(
    Transcript transcript, {
    required double degreeCredits,
    required double perTerm,
    required Prices prices,
    double waiver = 0,
    Iterable<String> retakes = const [],
    DegreeMap? map,
    int? next,
  }) {
    final left = transcript.creditsAfterNow(degreeCredits);
    if (left == null) return null;

    // Courses that weren't passed are among the credits left.
    final again = <FeeCourse>[];
    var known = 0.0;
    void add(String key, double credits, {bool isLeft = true}) {
      // More of them than credits left: not all are needed.
      if (isLeft && known + credits > left) return;
      if (isLeft) known += credits;
      again.add(FeeCourse(
        credits,
        firstRetake: transcript.priceShare(key) < 1,
        waivable: false,
      ));
    }

    for (final c in [
      ...transcript.counted.where((c) => c.point! <= 0),
      ...transcript.withdrawn,
    ]) {
      final key = normalizeCourseCode(c.courseCode!);
      if (!transcript.isRunning(key)) add(key, c.credit ?? 0);
    }
    final project = [
      for (final c in map?.project ?? const <MapCourse>[])
        if (c.taken == null) c.credit ?? 0,
    ].fold(0.0, (sum, c) => sum + c);
    final projectLeft = math.min(project, left - known);

    var retakeCredits = 0.0;
    for (final key in retakes) {
      final course = transcript.latest(key);
      if (course == null || !transcript.hasPassed(key)) continue;
      retakeCredits += course.credit ?? 0;
      add(key, course.credit ?? 0, isLeft: false);
    }

    final byCredits = ((left + retakeCredits) / perTerm).ceil();
    final byOrder = left > 0 ? map?.trimestersInOrder ?? 0 : 0;
    final terms = math.max(byCredits, byOrder);
    return ToGraduate._(
      creditsLeft: left,
      retakeCredits: retakeCredits,
      perTerm: perTerm,
      byCredits: byCredits,
      byOrder: byOrder,
      cost: FeeEstimate.of(
        [
          FeeCourse(left - known - projectLeft),
          FeeCourse(projectLeft, waivable: false),
          ...again,
        ],
        perCredit: prices.perCredit,
        trimesterFee: prices.trimesterFee * terms,
        waiver: waiver,
      ),
      lastTerm: next == null || terms == 0 ? null : termAfter(next, terms - 1),
    );
  }
}

/// The credits a trimester the student wants to take. Null until they say.
final chosenPaceProvider = StateProvider<double?>((ref) {
  ref.watch(sessionEpochProvider);
  return null;
});

const leastPace = 3.0, mostPace = 24.0;

/// Credits a trimester: chosen, or as many as now, or as in the last one.
final paceProvider = Provider<double>((ref) {
  final chosen = ref.watch(chosenPaceProvider);
  if (chosen != null) return chosen;
  final history = ref.watch(courseHistoryProvider).dataOrNull;
  final now = [
    for (final c in history?.courses ?? const <Never>[])
      if (c.isRunning) c.credit ?? 0.0,
  ].fold<double>(0, (sum, c) => sum + c);
  final terms = [...?history?.trimesterGpas]
    ..sort((a, b) => termCode(a.trimester).compareTo(termCode(b.trimester)));
  final usual = now > 0 ? now : terms.lastOrNull?.credit ?? 0;
  return usual <= 0
      ? 12
      : usual.roundToDouble().clamp(leastPace, mostPace).toDouble();
});

/// Null until the history and the bill are there, or if UCAM doesn't say enough.
final toGraduateProvider = Provider<ToGraduate?>((ref) {
  final transcript = ref.watch(transcriptProvider);
  final bill = ref.watch(billProvider).dataOrNull;
  final credits = ref.watch(degreeCreditsProvider);
  if (transcript == null || bill == null || credits == null) return null;
  return ToGraduate.of(
    transcript,
    degreeCredits: credits,
    perTerm: ref.watch(paceProvider),
    prices: pricesOf(bill),
    waiver: ref.watch(waiverProvider),
    retakes: ref.watch(pickedRetakesProvider).keys,
    map: ref.watch(degreeMapProvider),
    next: ref.watch(plannedTermProvider),
  );
});
