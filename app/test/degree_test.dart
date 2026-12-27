import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/term_code.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/plan/curriculum.dart';
import 'package:open_campus/features/plan/degree_map.dart';
import 'package:open_campus/features/plan/degree_page.dart';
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

final _c138 = Curriculum.withCredits(138)!;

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
    test('add up to their credits', () {
      for (final c in curricula) {
        expect(c.groups.fold(0.0, (sum, g) => sum + g.credits), c.credits,
            reason: 'in groups');
        for (final g in c.groups) {
          final courses = [
            for (final code in g.courses) curriculumCredits(code)
          ];
          final sum = switch (g.choose) {
            null => courses.fold(0.0, (sum, c) => sum + c!),
            final n => n * 3,
          };
          expect(sum, g.credits, reason: '${c.credits}: ${g.name}');
        }
      }
    });

    test('name every course and list none twice as required', () {
      for (final c in curricula) {
        final required = [
          for (final g in c.groups)
            if (g.choose == null) ...g.courses,
        ];
        expect(required.toSet(), hasLength(required.length));
        for (final code in [
          ...c.groups.expand((g) => g.courses),
          ...c.majors.followedBy(c.newerMajors).expand((m) => m.courses),
        ]) {
          expect(curriculumTitles, contains(code));
        }
      }
    });

    test('are chosen by the credits, or else by the admission', () {
      expect(Curriculum.withCredits(137)!.credits, 137);
      expect(Curriculum.withCredits(140), isNull);
      expect(Curriculum.withCredits(null), isNull);
      expect(Curriculum.admittedIn(null).credits, 138);
      expect(Curriculum.admittedIn(261).credits, 138);
      expect(Curriculum.admittedIn(262).credits, 141);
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
      expect(optional.isDone, isTrue);
      expect(optional.slots, List.filled(3, CourseState.done));
      expect(map.others, hasLength(2));
    });

    test('knows how long the longest chain of courses takes', () {
      // CSE 1110, 1111, 2215, 3521, 3411, 3421 at least.
      expect(_map([]).trimestersInOrder, greaterThanOrEqualTo(6));
      final done = [
        for (final g in _c138.groups)
          if (g.choose == null && g.name != projectGroup)
            for (final code in g.courses) _course(code, 'A'),
      ];
      expect(_map(done).trimestersInOrder, 3, reason: 'the project');
      expect(
          _map([...done, _course('CSE 4000A', null, credit: 2, term: '261')])
              .trimestersInOrder,
          2);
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
              if (g.name != projectGroup)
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
                program: 'BBA', completedCredits: 60, degreeRequirement: 126))),
      ]);
      expect(find.text('of 126 for your degree'), findsOneWidget);
      expect(find.textContaining('aren’t in the app yet'), findsOneWidget);
      expect(find.text('Core'), findsOneWidget, reason: 'UCAM’s own group');
      expect(find.text('Credits of your curriculum'), findsNothing);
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
