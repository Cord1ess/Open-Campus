import '../../core/domain/programme.dart';
import 'curricula/ais.dart';
import 'curricula/bba.dart';
import 'curricula/civil.dart';
import 'curricula/cse.dart';
import 'curricula/data_science.dart';
import 'curricula/economics.dart';
import 'curricula/eee.dart';
import 'curricula/english.dart';
import 'curriculum.dart';

/// How the app came to a curriculum.
enum CurriculumSource { chosen, ucam, admission }

/// An undergraduate programme whose courses the app knows.
class Programme {
  final String name;
  final RegExp _pattern;

  /// The oldest first.
  final List<Curriculum> curricula;

  /// Where the prerequisites are from.
  final String source;

  /// What else to know about which curriculum is whose.
  final String? note;

  Programme._(this.name, String pattern, this.curricula,
      {this.source = 'the curriculum on UIU’s website', this.note})
      : _pattern = RegExp(pattern, caseSensitive: false);

  /// The first that fits counts: "BBA in AIS" has both names.
  static final all = [
    Programme._('CSE', r'computer science|\b(bs)?cse\b', cseCurricula,
        source: 'the CSE department’s course offering for Spring 2027',
        note: 'The one with 141 is for students from Summer 2026 on.'),
    Programme._('EEE', r'electrical|\b(bs)?eee\b', eeeCurricula),
    Programme._('Civil Engineering', r'civil|\b(bs)?ce\b', civilCurricula),
    Programme._(
        'Data Science', r'data science|\b(bs)?ds\b', dataScienceCurricula,
        note: 'The courses are those for students from Fall 2023 on.'),
    Programme._('BBA in AIS', r'accounting|\bais\b', aisCurricula),
    Programme._('BBA', r'business administration|\bbba\b', bbaCurricula),
    Programme._('Economics', r'economics|\b(bs)?eco(n)?\b', economicsCurricula),
    Programme._('English', r'\benglish\b|\bba ?eng\b', englishCurricula,
        note: 'The courses are those UIU’s website shows now. It doesn’t say '
            'since when they apply.'),
  ];

  /// Null for a graduate programme or one the app doesn't know.
  static Programme? of(String? name) =>
      name == null || isGraduateProgramme(name)
          ? null
          : all.where((p) => p._pattern.hasMatch(name)).firstOrNull;

  /// The first admission trimester (termCode) the app has the courses for. Null
  /// if there is no such limit.
  int? get since => curricula.first.from;

  /// The curriculum of a student: the one they chose, or the one with the credits
  /// UCAM asks for, or else the one of their admission trimester (termCode).
  /// Null for who was admitted before the first one the app has.
  ({Curriculum curriculum, CurriculumSource source})? curriculumOf(
      {Curriculum? chosen, double? credits, int? admission}) {
    if (chosen != null && curricula.contains(chosen)) {
      return (curriculum: chosen, source: CurriculumSource.chosen);
    }
    if ((admission ?? 9999) < (since ?? 0)) return null;
    final fitting = [
      for (final c in curricula)
        if (credits != null && (c.credits - credits).abs() < 0.5) c,
    ];
    if (fitting.length == 1) {
      return (curriculum: fitting.single, source: CurriculumSource.ucam);
    }
    final possible = fitting.isEmpty ? curricula : fitting;
    return (
      // The newest that had begun by then. Without the trimester, not one of
      // those that have just begun.
      curriculum: possible.lastWhere((c) => (c.from ?? 0) <= (admission ?? 261),
          orElse: () => possible.first),
      source: CurriculumSource.admission,
    );
  }
}
