import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
import 'package:open_campus/features/sections/simulator_engine.dart';

/// Compares the engine with trying every combination, on small random inputs.

const _prefs = SimulatorPreferences();

double _score(List<CoursePreference> wanted, List<CatalogSection?> picks,
    SimulatorPreferences prefs) {
  var score = 0.0;
  final days = <String>{};
  for (final (i, w) in wanted.indexed) {
    final s = picks[i];
    if (s == null) {
      score += 1000;
      continue;
    }
    days.addAll(s.schedule.map((x) => x.day));
    if (w.preferredFacultyCodes.isNotEmpty) {
      final rank = w.preferredFacultyCodes.indexOf(s.facultyCode!);
      score += 100 * (rank < 0 ? w.preferredFacultyCodes.length + 1 : rank);
    }
    for (final x in s.schedule) {
      final window = prefs.timeWindow;
      if (window != null &&
          x.hasValidTimes &&
          (x.startMin! < window.earliestMin || x.endMin! > window.latestMin)) {
        score += 8;
      }
    }
    for (final other in picks.take(i)) {
      if (other != null && other.conflictsWith(s)) score += 5000;
    }
  }
  return score + 3 * days.length;
}

bool _clashFree(List<CatalogSection?> picks) {
  final s = picks.nonNulls.toList();
  return [
    for (var i = 0; i < s.length; i++)
      for (var j = 0; j < i; j++) !s[i].conflictsWith(s[j]),
  ].every((ok) => ok);
}

String _times(CatalogSection? s) => s == null
    ? '-'
    : (s.schedule.map((x) => '${x.day}${x.startMin}-${x.endMin}').toList()
          ..sort())
        .join(',');

/// Scores of the best schedule for every distinct set of class times.
List<double> _bruteForce(
    List<CoursePreference> wanted, SimulatorPreferences prefs) {
  var combos = <List<CatalogSection?>>[[]];
  for (final w in wanted) {
    final usable = w.course.sections
        .where(
            (s) => !s.schedule.any((x) => prefs.avoid.any((b) => b.blocks(x))))
        .toList();
    combos = [
      for (final c in combos)
        for (final s in usable.isEmpty ? [null] : usable) [...c, s],
    ];
  }
  final clean = combos.where(_clashFree).toList();
  final best = <String, double>{};
  for (final c in clean.isEmpty ? combos : clean) {
    final score = _score(wanted, c, prefs);
    best.update(c.map(_times).join('|'), (v) => min(v, score),
        ifAbsent: () => score);
  }
  return best.values.toList()..sort();
}

void main() {
  test('matches an exhaustive search on 300 random course loads', () {
    final random = Random(20261225);
    const patterns = [
      ['Saturday', 'Tuesday'],
      ['Sunday', 'Wednesday'],
      ['Monday'],
      ['Saturday'],
      ['Sunday'],
    ];
    const starts = ['08:30', '09:51', '11:11', '12:31', '13:51', '15:11'];
    const ends = ['09:50', '11:10', '12:30', '13:50', '15:10', '16:30'];

    CatalogSection section(int i) {
      final days = patterns[random.nextInt(patterns.length)];
      final at = random.nextInt(starts.length);
      // Labs run over two slots; now and then a time is unknown.
      final until = min(at + (days.length == 1 ? 1 : 0), ends.length - 1);
      final unknown = random.nextInt(25) == 0;
      return CatalogSection(
        section: '$i',
        facultyCode: 'F${random.nextInt(5)}',
        schedule: random.nextInt(20) == 0
            ? const []
            : [
                for (final d in days)
                  ScheduleSlot(
                      day: d,
                      start: unknown ? 'TBA' : starts[at],
                      end: unknown ? 'TBA' : ends[until]),
              ],
      );
    }

    var clashing = 0;
    for (var round = 0; round < 300; round++) {
      final wanted = [
        for (var c = 0; c < 2 + random.nextInt(4); c++)
          CoursePreference(
            formalCode: 'C$c',
            course: CatalogCourse(formalCode: 'C$c', sections: [
              for (var i = 0; i < 1 + random.nextInt(6); i++) section(i),
            ]),
            preferredFacultyCodes: [
              ...{
                for (var i = 0; i < random.nextInt(4); i++)
                  'F${random.nextInt(5)}'
              },
            ],
          ),
      ];
      final prefs = SimulatorPreferences(
        timeWindow: random.nextBool()
            ? const TimeWindow(earliestMin: 9 * 60, latestMin: 15 * 60)
            : null,
        avoid: random.nextInt(3) == 0
            ? const [
                AvoidBlock(day: 'Saturday', startMin: 8 * 60, endMin: 10 * 60)
              ]
            : const [],
      );

      final expected = _bruteForce(wanted, prefs);
      final actual = SimulatorEngine(wanted: wanted, prefs: prefs).build();
      if (!actual.first.conflictFree) clashing++;

      expect(actual.map((c) => c.score.round()),
          expected.take(20).map((s) => s.round()),
          reason: 'round $round');
      for (final c in actual) {
        final picks = [
          for (final p in c.picks)
            // An unschedulable course is represented by an empty section.
            p.section.section == null ? null : p.section,
        ];
        expect(_score(wanted, picks, prefs), closeTo(c.score, 1e-6));
        expect(c.conflictFree, _clashFree(picks));
      }
    }
    expect(clashing, inInclusiveRange(5, 290),
        reason: 'the sample should cover both passes');
  });

  test('keeps the preferred faculty of a course listed late', () {
    // Many equally good options for the first courses used to use up the search
    // before it ever reached the last course's preferred section.
    CatalogCourse course(String code, String day, String faculty) =>
        CatalogCourse(formalCode: code, sections: [
          for (final (i, h) in [8, 10, 12, 14, 16].indexed)
            CatalogSection(
              section: '$i',
              facultyCode: i == 4 ? faculty : 'X$i',
              schedule: [ScheduleSlot(day: day, start: '$h:00', end: '$h:50')],
            ),
        ]);
    final best = SimulatorEngine(
      wanted: [
        for (final day in ['Saturday', 'Sunday', 'Monday', 'Tuesday'])
          CoursePreference(
              formalCode: day,
              course: course(day, day, 'WANT'),
              preferredFacultyCodes: day == 'Saturday' ? ['WANT'] : const []),
        // Free at one time only, and that is the preferred slot of Saturday.
        const CoursePreference(
          formalCode: 'Lab',
          course: CatalogCourse(formalCode: 'Lab', sections: [
            CatalogSection(section: 'A', facultyCode: 'L', schedule: [
              ScheduleSlot(day: 'Saturday', start: '08:00', end: '08:50')
            ]),
          ]),
        ),
      ],
      prefs: _prefs,
    ).build().first;
    expect(best.isPerfect, isTrue);
    expect(best.picks.first.section.facultyCode, 'WANT');
  });

  group('explanations', () {
    const sat = [ScheduleSlot(day: 'Saturday', start: '08:30', end: '09:50')];
    CoursePreference want(String name, List<CatalogSection> sections,
            [List<String> faculty = const []]) =>
        CoursePreference(
            formalCode: name,
            course: CatalogCourse(formalCode: name, sections: sections),
            preferredFacultyCodes: faculty);
    ScheduleCandidate best(List<CoursePreference> wanted,
            [SimulatorPreferences prefs = _prefs]) =>
        SimulatorEngine(wanted: wanted, prefs: prefs).build().first;

    test('a missed faculty is stated without claiming why', () {
      final c = best([
        want('A', const [
          CatalogSection(section: '1', facultyName: 'Dr. B', schedule: sat)
        ], [
          'WANT'
        ])
      ]);
      expect(c.sacrifices,
          ['For A, this uses Dr. B, who isn’t one of your preferred faculty.']);
    });

    test('a course without sections differs from one that is blocked', () {
      expect(best([want('A', const [])]).sacrifices,
          ['A has no sections on offer.']);
      expect(
          best(
              [
                want('A', const [CatalogSection(section: '1', schedule: sat)])
              ],
              const SimulatorPreferences(avoid: [
                AvoidBlock(day: 'Saturday', startMin: 0, endMin: 24 * 60)
              ])).sacrifices,
          ['Every section of A falls in a time you blocked.']);
    });

    test('a clash names the courses involved', () {
      final c = best([
        want('A', const [CatalogSection(section: '1', schedule: sat)]),
        want('B', const [CatalogSection(section: '1', schedule: sat)]),
      ]);
      expect(c.conflictFree, isFalse);
      expect(c.sacrifices, ['A and B overlap in time.']);
    });

    test('an unknown time is not reported as a certain overlap', () {
      final c = best([
        want('A', const [CatalogSection(section: '1', schedule: sat)]),
        want('B', const [
          CatalogSection(section: '1', schedule: [
            ScheduleSlot(day: 'Saturday', start: 'TBA', end: 'TBA')
          ])
        ]),
      ]);
      expect(c.sacrifices.single, contains('may overlap'));
    });
  });
}
