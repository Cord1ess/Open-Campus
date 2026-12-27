import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/course_code.dart';
import 'package:open_campus/core/domain/term_code.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/plan/curricula/cse.dart';
import 'package:open_campus/features/plan/curriculum.dart';
import 'package:open_campus/features/plan/degree_map.dart';
import 'package:open_campus/features/plan/degree_page.dart';
import 'package:open_campus/features/plan/programmes.dart';
import 'package:open_campus/features/plan/to_graduate.dart';
import 'package:open_campus/features/plan/transcript.dart';
import 'package:open_campus/features/plan/tuition_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

HistoryCourse _course(String code, String? grade,
        {double credit = 3, String term = '253', String? name}) =>
    HistoryCourse(
      courseCode: code,
      courseName: name,
      trimester: term,
      credit: credit,
      grade: grade,
      point: switch (grade) {
        'A' => 4,
        'C' => 2,
        'F' => 0,
        'W' => 0,
        _ => null
      },
      isRunning: grade == null,
    );

Transcript _transcript(List<HistoryCourse> courses,
        {double completed = 0, String program = 'BSCSE'}) =>
    Transcript(CourseHistoryData(
        program: program, completedCredits: completed, courses: courses));

final _c138 = cseCurricula[1];

DegreeMap _map(List<HistoryCourse> courses, {Curriculum? curriculum}) =>
    DegreeMap.of(curriculum ?? _c138, _transcript(courses));

MapGroup _group(DegreeMap map, String name) =>
    map.groups.singleWhere((g) => g.name == name);

CourseState _state(DegreeMap map, String code) =>
    map.groups.expand((g) => g.courses).firstWhere((c) => c.code == code).state;

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the curricula', () {
    final all = [
      for (final p in Programme.all)
        for (final c in p.curricula) (name: '${p.name} ${c.label}', c: c),
    ];
    Iterable<String> codes(Curriculum c) =>
        {for (final g in c.groups) ...g.courses};

    test('add up to their credits', () {
      for (final (:name, :c) in all) {
        expect(c.groups.fold(0.0, (sum, g) => sum + g.credits), c.credits,
            reason: name);
        for (final g in c.groups) {
          final courses = [
            for (final code in g.courses) curriculumCredits(code)
          ];
          final sum = switch (g.choose) {
            null => courses.fold(0.0, (sum, c) => sum + c!),
            final n => n * courses.map((c) => c ?? 3).reduce(math.max),
          };
          expect(sum, g.credits, reason: '$name: ${g.name}');
        }
      }
    });

    test('name every course and list none twice as required', () {
      for (final (:name, :c) in all) {
        final required = [
          for (final g in c.groups)
            if (g.choose == null) ...g.courses,
        ];
        expect(required.toSet(), hasLength(required.length), reason: name);
        for (final g in c.groups) {
          expect(g.courses.toSet(), hasLength(g.courses.length),
              reason: '$name: ${g.name}');
        }
        expect(curriculumTitles.keys, containsAll(codes(c)), reason: name);
      }
    });

    test('have the courses of their majors among the electives', () {
      for (final (:name, :c) in all) {
        final electives = {
          for (final g in c.groups)
            if (g.name == electiveGroup) ...g.courses,
        };
        for (final m in c.majors.followedBy(c.newerMajors)) {
          expect(electives, containsAll(m.courses), reason: name);
          expect(m.courses.length, greaterThanOrEqualTo(m.needs));
          expect(m.required, lessThanOrEqualTo(m.needs));
        }
      }
    });

    test('ask only for courses before others that are in them, in no circle',
        () {
      for (final (:name, :c) in all) {
        final known = {for (final code in codes(c)) normalizeCourseCode(code)};
        int depth(String key, [int above = 0]) {
          expect(above, lessThan(15), reason: '$name: $key');
          return 1 +
              c.prerequisites
                  .before(key)
                  .map((k) => depth(k, above + 1))
                  .fold(0, math.max);
        }

        for (final key in known) {
          expect(known, containsAll(c.prerequisites.before(key)),
              reason: '$name: $key');
          depth(key);
        }
      }
    });

    test('belong to the programme as UCAM may name it', () {
      for (final (text, name) in [
        ('B.Sc. in Computer Science & Engineering', 'CSE'),
        ('BSCSE', 'CSE'),
        ('B.Sc. in Data Science', 'Data Science'),
        ('BSEEE', 'EEE'),
        ('B.Sc. in Electrical and Electronic Engineering', 'EEE'),
        ('B.Sc. in Civil Engineering', 'Civil Engineering'),
        ('BBA', 'BBA'),
        ('Bachelor of Business Administration', 'BBA'),
        ('BBA in Accounting & Information Systems', 'BBA in AIS'),
        ('BSECO', 'Economics'),
        ('BA in English', 'English'),
        ('B.Pharm', null),
        ('BSS in Media Studies and Journalism', null),
        ('M.Sc. in CSE', null),
        ('MBA', null),
        ('Master of Business Administration', null),
        ('MS in Economics', null),
        (null, null),
      ]) {
        expect(Programme.of(text)?.name, name, reason: text);
      }
    });

    test('are chosen by the credits, or else by the admission', () {
      String? label(String programme,
              {double? credits, int? admission, Curriculum? chosen}) =>
          Programme.of(programme)!
              .curriculumOf(
                  credits: credits, admission: admission, chosen: chosen)
              ?.curriculum
              .label;
      expect(label('CSE', credits: 137, admission: 262), '137');
      expect(label('CSE'), '138');
      expect(label('CSE', credits: 140, admission: 261), '138');
      expect(label('CSE', admission: 181), '138');
      expect(label('CSE', admission: 262), '141');
      expect(label('CSE', credits: 137, chosen: cseCurricula.last), '141');
      expect(label('BBA', credits: 124, admission: 251), '2021–2022');
      expect(label('BBA', chosen: cseCurricula.last), 'Since 2023',
          reason: 'one of another programme doesn’t count');
      expect(label('BBA', credits: 124, admission: 183), isNull,
          reason: 'before the first one that is known');
      expect(label('EEE', credits: 140, admission: 223), '2021–2022');
      expect(label('EEE', credits: 140, admission: 253), 'Since 2023');
      expect(label('BSECO', credits: 122, admission: 262), '2023–2026');
      expect(label('BSECO', credits: 122, admission: 271), 'Fall 2026 on');
      expect(label('English', credits: 126, admission: 181), isNotNull);
    });
  });

  group('the degree map', () {
    test('tells done, running, open, soon and locked courses apart', () {
      final map = _map([
        _course('CSE 1110', 'A', credit: 1),
        _course('CSE 1111', null, term: '261'),
        _course('MATH 1151', 'F'),
      ]);
      expect(_state(map, 'CSE 1110'), CourseState.done);
      expect(_state(map, 'CSE 1111'), CourseState.running);
      expect(_state(map, 'CSE 1112'), CourseState.open);
      expect(_state(map, 'MATH 1151'), CourseState.open, reason: 'again');
      expect(_state(map, 'CSE 2215'), CourseState.soon);
      expect(_state(map, 'CSE 2217'), CourseState.locked);
      expect(_state(map, 'CSE 4000A'), CourseState.locked,
          reason: 'needs 85 credits');
      expect(_group(map, 'Mathematics').courses.first.isFailed, isTrue);
    });

    test('puts what the most courses wait for first', () {
      final map = _map([]);
      expect(map.next.first.course.code, 'CSE 1110');
      final waiting = [for (final n in map.next) n.waiting];
      expect(waiting, [...waiting]..sort((a, b) => b.compareTo(a)));
    });

    test('knows the codes from before UIU renumbered its courses', () {
      final map = _map([
        _course('CSI 211', 'A'),
        _course('CSI 212', 'A', credit: 1),
      ]);
      expect(_state(map, 'CSE 1115'), CourseState.done);
      expect(_state(map, 'CSE 4165'), CourseState.open,
          reason: 'its prerequisites are done');
      expect(map.others, isEmpty);
    });

    test('counts a course once', () {
      final map = _map([
        _course('CSE 4165', 'A'),
        _course('CSE 4181', 'A'),
        _course('CSE 4763', 'A'),
      ]);
      expect(
          _group(map, 'Programming, optional').taken.single.code, 'CSE 4165');
      expect([for (final c in _group(map, electiveGroup).taken) c.code],
          unorderedEquals(['CSE 4181', 'CSE 4763']),
          reason: 'the second one is an elective, and CSE 4765 is CSE 4763');
      expect(
          map.majors
              .singleWhere((m) => m.major.name == 'Software Engineering')
              .taken,
          1);
    });

    test('takes no more optional courses than count', () {
      final map = _map([
        for (final code in ['ECO 4101', 'SOC 4101', 'PSY 2101', 'BAN 2501'])
          _course(code, 'A'),
        _course('XYZ 1', 'A'),
      ]);
      final optional = _group(map, 'General education, optional');
      expect(optional.taken, hasLength(3));
      expect(optional.slots, List.filled(3, CourseState.done));
      expect(map.others, hasLength(2));
    });

    test('knows how long the longest chain of courses takes', () {
      // CSE 1110, 1111, 2215, 3521, 3411, 3421 at least.
      expect(_map([]).trimestersInOrder, greaterThanOrEqualTo(6));
      final done = [
        for (final g in _c138.groups)
          if (g.choose == null && !g.isProject)
            for (final code in g.courses) _course(code, 'A'),
      ];
      expect(_map(done).trimestersInOrder, 3, reason: 'the project');
      expect(
          _map([...done, _course('CSE 4000A', null, credit: 2, term: '261')])
              .trimestersInOrder,
          2);
    });

    test('counts what every student of a major takes and what they choose', () {
      final bba = Programme.of('BBA')!.curricula.last;
      final marketing = bba.majors.first;
      DegreeMap of(int required, int optional) => _map([
            for (final code in [
              ...marketing.courses.take(required),
              ...marketing.courses.skip(5).take(optional),
            ])
              _course(code, 'A'),
          ], curriculum: bba);
      expect(of(5, 1).majors.first.taken, 6);
      expect(of(2, 5).majors.first.taken, 4, reason: 'three are missing');
      expect(of(5, 2).majors.first.required, hasLength(5));
    });

    test('has one of two final projects, after the whole core', () {
      final economics = Programme.of('BSECO')!.curricula.last;
      final core = _group(_map([], curriculum: economics), 'Core').group;
      final empty = _map([], curriculum: economics);
      expect(empty.project, hasLength(1));
      expect(empty.groups.last.courses.first.missing!.courses, core.courses);
      final done = _map([for (final c in core.courses) _course(c, 'A')],
          curriculum: economics);
      expect(_state(done, 'ECO 4396'), CourseState.open);
      expect(_map([_course('ECO 4397', 'A')], curriculum: economics).project,
          isEmpty);
    });

    test('knows the new courses of Economics as the old ones', () {
      final older = Programme.of('BSECO')!.curricula[1];
      final map = _map([_course('ECO 2316', 'A')], curriculum: older);
      expect(_state(map, 'ECO 2314'), CourseState.done);
      expect(map.others, isEmpty);
    });

    test('finds a place for the courses of a real history', () {
      final map = DegreeMap.of(_c138, Transcript(longHistory));
      expect(map.others, isEmpty);
      expect(map.running, 5);
      expect(_state(map, 'CSE 4000A'), CourseState.running);
    });
  });

  group('the way to graduation', () {
    const prices = (perCredit: 1000.0, trimesterFee: 500.0);
    ToGraduate cost(Transcript t,
            {double all = 138,
            double pace = 10,
            double waiver = 0,
            List<String> retakes = const [],
            DegreeMap? map}) =>
        ToGraduate.of(t,
            degreeCredits: all,
            perTerm: pace,
            prices: prices,
            waiver: waiver,
            retakes: retakes,
            map: map,
            next: 271)!;

    test('is the credits after this trimester and a fee for each one', () {
      final rest = cost(_transcript([_course('A 1', null), _course('A 2', 'A')],
          completed: 110));
      expect(rest.creditsLeft, 25);
      expect(rest.terms, 3);
      expect(rest.lastTerm, 273);
      expect(rest.cost.total, 25000 + 3 * 500);
    });

    test('has failed and withdrawn courses at half price without a waiver', () {
      final rest = cost(
          _transcript([_course('A 1', 'F'), _course('A 2', 'W')],
              completed: 118),
          waiver: 0.5);
      // 20 credits: 6 again at half price, 14 new ones with half waived.
      expect(rest.creditsLeft, 20);
      expect(rest.cost.total, 3000 + 7000 + 2 * 500);
    });

    test('adds chosen retakes to the credits', () {
      final rest = cost(_transcript([_course('A1', 'C')], completed: 128),
          retakes: ['A1', 'B2']);
      expect(rest.retakeCredits, 3);
      expect(rest.terms, 2, reason: '13 credits');
      expect(rest.cost.total, 10000 + 1500 + 2 * 500);
    });

    test('has the final project without a waiver, one part a trimester', () {
      final t = _transcript([], completed: 132);
      final done = DegreeMap.of(
          _c138,
          _transcript([
            for (final g in _c138.groups)
              if (!g.isProject)
                for (final code in g.courses) _course(code, 'A'),
          ]));
      final rest = cost(t, waiver: 1, map: done);
      expect(rest.byCredits, 1);
      expect(rest.terms, 3);
      expect(rest.cost.total, 6000 + 3 * 500);
    });

    test('is over when nothing is left', () {
      final rest = cost(_transcript([_course('A 1', null)], completed: 135));
      expect(rest.terms, 0);
      expect(rest.lastTerm, isNull);
    });

    test('isn’t known without the completed credits', () {
      final t = Transcript(const CourseHistoryData(program: 'BSCSE'));
      expect(ToGraduate.of(t, degreeCredits: 138, perTerm: 9, prices: prices),
          isNull);
    });

    test('counts trimesters over the end of the year', () {
      expect(termAfter(263), 271);
      expect(termAfter(271, 0), 271);
      expect(termAfter(262, 5), 281);
    });
  });

  group('the pages', () {
    const tall = Size(390, 6000);

    testWidgets('show the map, by the credits UCAM asks for', (tester) async {
      await pumpPage(tester, pages['degree']!(), size: tall);
      expect(find.text('of 137 for your degree'), findsOneWidget);
      expect(
          find.textContaining('the credits UCAM asks of you'), findsOneWidget);
      expect(find.text('University course'), findsOneWidget);
      await tester.tap(find.text('141'));
      await settle(tester);
      expect(find.text('of 141 for your degree'), findsOneWidget);
      expect(find.text('University course'), findsNothing);
      await tester.tap(find.text('Mathematics'));
      await settle(tester);
      expect(find.text('Probability and Statistics'), findsOneWidget);
    });

    testWidgets('lead to the majors and the cost', (tester) async {
      await pumpPage(tester, pages['degree']!(), size: tall);
      await tester.tap(find.text('Electives and majors'));
      await settle(tester);
      expect(find.text('Electives taken'), findsOneWidget);
      expect(find.text('AI and Data Science'), findsOneWidget);
    });

    testWidgets('say so for other programmes', (tester) async {
      await pumpPage(tester, const DegreePage(), size: tall, overrides: [
        courseHistoryProvider.overrideWith((ref) => FixedResource(
            ref,
            const CourseHistoryData(
                program: 'BSS in MSJ',
                completedCredits: 60,
                degreeRequirement: 126))),
      ]);
      expect(find.text('of 126 for your degree'), findsOneWidget);
      expect(find.textContaining('aren’t in the app yet'), findsOneWidget);
      expect(find.text('Core'), findsOneWidget, reason: 'UCAM’s own group');
      expect(find.text('Credits of your curriculum'), findsNothing);
    });

    testWidgets('have the majors of BBA with their required courses',
        (tester) async {
      await pumpPage(tester, const DegreePage(), size: tall, overrides: [
        courseHistoryProvider.overrideWith((ref) => FixedResource(
            ref,
            const CourseHistoryData(
                program: 'BBA', completedCredits: 60, degreeRequirement: 125))),
      ]);
      expect(find.text('When you were admitted'), findsOneWidget);
      expect(find.textContaining('the curriculum on UIU’s website'),
          findsOneWidget);
      await tester.tap(find.text('2021–2022'));
      await settle(tester);
      expect(find.text('of 124 for your degree'), findsOneWidget);
      await tester.tap(find.text('Electives and majors'));
      await settle(tester);
      expect(find.textContaining('seven courses of one major'), findsOneWidget);
      await tester.tap(find.text('Marketing'));
      await settle(tester);
      expect(find.text('All of these'), findsOneWidget);
      expect(find.text('And 2 of these'), findsOneWidget);
    });

    testWidgets('show what the rest will cost at another pace', (tester) async {
      await pumpPage(tester, const TuitionPage(), size: tall);
      expect(find.text('Until you graduate'), findsNothing);
      await tester.tap(find.text('Until graduation'));
      await settle(tester);
      expect(find.text('Until you graduate'), findsOneWidget);
      expect(find.text('9'), findsOneWidget, reason: 'as many as now');
      await tester.tap(find.byTooltip('More credits'));
      await settle(tester);
      expect(find.text('10'), findsOneWidget);
    });

    testWidgets('say when the cost isn’t known', (tester) async {
      await pumpPage(tester, const TuitionPage(untilGraduation: true),
          overrides: [
            courseHistoryProvider.overrideWith(
                (ref) => FixedResource(ref, const CourseHistoryData())),
          ]);
      expect(find.text('Not known yet'), findsOneWidget);
    });
  });
}
