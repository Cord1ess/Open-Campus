import '../../core/domain/course_code.dart';
import '../../core/domain/term_code.dart';
import '../academics/exam_slots_model.dart';

/// When one course has its exams.
class CourseExam {
  /// Several when it depends on the section.
  final Set<ExamSlot> slots;
  final bool onlyFinal;

  /// Of the only slot. Null if unknown: the sheets differ in their times.
  final ExamTime? time;
  const CourseExam(this.slots, {this.onlyFinal = false, this.time});

  /// The slot, unless it depends on the section.
  ExamSlot? get slot => slots.length == 1 ? slots.single : null;
}

enum ClashKind {
  /// The mid-terms and the finals are at the same time.
  both,

  /// Only the finals; at least one of the courses has no mid-term.
  finals,

  /// They can be, depending on the section.
  possible,
}

/// Two courses, by normalized code, with exams at the same time.
typedef ExamClash = ({String a, String b, ClashKind kind, ExamSlot at});

/// The exams of one trimester, from every routine that is of that trimester.
class ExamPlan {
  final Map<String, CourseExam> _exams;

  /// The routines these are from.
  final List<ExamSheet> sheets;

  /// When the three slots are, by the student's own department. Empty if unknown.
  final List<ExamTime> times;
  const ExamPlan._(this._exams, this.sheets, this.times);

  /// Of the trimester [term] ([termCode]). A routine of any other is left out,
  /// since the slots change. Where the sheets give a slot different times, the sheet
  /// with most of [mine] decides: that is the student's own department.
  factory ExamPlan.of(ExamSlotsData data, int? term,
      {Iterable<String> mine = const []}) {
    final sheets = [
      for (final s in data.sheets)
        if (s.courses.isNotEmpty &&
            term != null &&
            termCode(s.trimester) == term)
          s,
    ];
    final wanted = mine.toSet();
    int known(ExamSheet s) => s.courses
        .where((c) => wanted.contains(normalizeCourseCode(c.code)))
        .length;
    final own = sheets.isEmpty
        ? null
        : sheets.reduce((a, b) => known(b) > known(a) ? b : a);

    final slots = <String, Set<ExamSlot>>{};
    final withMid = <String>{};
    final times = <String, Set<ExamTime>>{};
    final ownTimes = <String, ExamTime>{};
    for (final s in sheets) {
      for (final c in s.courses) {
        final code = normalizeCourseCode(c.code);
        (slots[code] ??= {}).addAll(c.slots);
        if (!c.onlyFinal) withMid.add(code);
        final time = c.slots.length == 1
            ? s.times.elementAtOrNull(c.slots.single.slot - 1)
            : null;
        if (time == null) continue;
        (times[code] ??= {}).add(time);
        if (identical(s, own)) ownTimes[code] = time;
      }
    }
    return ExamPlan._({
      for (final MapEntry(key: code, value: at) in slots.entries)
        if (at.isNotEmpty)
          code: CourseExam(
            at,
            onlyFinal: !withMid.contains(code),
            time: at.length > 1
                ? null
                : ownTimes[code] ??
                    (times[code]?.length == 1 ? times[code]!.single : null),
          ),
    }, sheets, own?.times ?? const []);
  }

  /// Null if no routine lists the course. That is not the same as no exam.
  CourseExam? operator [](String code) => _exams[code];

  /// Two courses whose exams are, or may be, at the same time.
  ExamClash? between(String a, String b) {
    final x = this[a], y = this[b];
    if (x == null || y == null || a == b) return null;
    final shared = x.slots.intersection(y.slots);
    if (shared.isEmpty) return null;
    final kind = x.slot == null || y.slot == null
        ? ClashKind.possible
        : x.onlyFinal || y.onlyFinal
            ? ClashKind.finals
            : ClashKind.both;
    return (a: a, b: b, kind: kind, at: shared.first);
  }

  /// Every clash among [codes], the certain ones first.
  List<ExamClash> clashes(Iterable<String> codes) {
    final all = codes.toList();
    return [
      for (var i = 0; i < all.length; i++)
        for (var j = i + 1; j < all.length; j++)
          if (between(all[i], all[j]) case final clash?) clash,
    ]..sort((a, b) => a.kind.index.compareTo(b.kind.index));
  }

  /// The days with several exams at different times, with the courses in order.
  Map<int, List<String>> busyDays(Iterable<String> codes) {
    final days = <int, List<String>>{};
    for (final code in codes) {
      if (this[code]?.slot case final at?) (days[at.day] ??= []).add(code);
    }
    return {
      for (final day in days.keys.toList()..sort())
        if ({for (final c in days[day]!) this[c]!.slot}.length > 1)
          day: days[day]!
            ..sort(
                (a, b) => this[a]!.slot!.slot.compareTo(this[b]!.slot!.slot)),
    };
  }
}
