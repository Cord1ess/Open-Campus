import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/courses/course_standing.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/plan/cgpa_analysis.dart';
import 'package:open_campus/features/plan/gpa_page.dart';
import 'package:open_campus/features/plan/gpa_state.dart';
import 'package:open_campus/features/plan/grade_outlook.dart';
import 'package:open_campus/features/plan/retakes_page.dart';
import 'package:open_campus/features/plan/shaped_page.dart';
import 'package:open_campus/features/plan/transcript.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

HistoryCourse _course(String code, double point,
        {String term = '253', double credit = 3, String? name}) =>
    HistoryCourse(
        courseCode: code,
        courseName: name ?? code,
        trimester: term,
        credit: credit,
        point: point);

Transcript _transcript(List<HistoryCourse> courses,
        {List<TrimesterGpa> gpas = const []}) =>
    Transcript(CourseHistoryData(courses: courses, trimesterGpas: gpas));

final _long = [
  courseHistoryProvider.overrideWith((ref) => FixedResource(ref, longHistory)),
];

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('where a course is heading', () {
    test('only the marks that are left can go worse or better', () {
      // 80 % so far with half of the marks left: 75, 80 or 85 in the end.
      expect(const CourseStanding(40, 50).outlook,
          (low: 2.67, likely: 3.0, high: 3.33));
      // Nothing left, nothing open.
      expect(const CourseStanding(80, 100).outlook, exactly(3));
    });

    test('nobody gets more than all of the rest', () {
      expect(const CourseStanding(29, 30).outlook.high, 4);
      expect(const CourseStanding(1, 30).outlook.low, 0);
    });

    test(
        'usual grades are the middle ones, of the same kind if there are enough',
        () {
      final theory = [
        for (final p in [0.0, 2.0, 3.0, 3.33, 4.0]) _course('CSE $p', p)
      ];
      expect(UsualGrades(theory).of(CourseKind.theory),
          (low: 2.0, likely: 3.0, high: 3.33));
      final labs = [
        for (var i = 0; i < 4; i++)
          _course('LAB $i', 4, name: 'Some Laboratory')
      ];
      final both = UsualGrades([...theory, ...labs]);
      expect(both.of(CourseKind.lab), exactly(4));
      expect(both.of(CourseKind.theory)!.likely, 3);
      expect(UsualGrades(theory.take(3)).of(CourseKind.theory), isNull);
    });

    test('a line is safe, likely, possible or out of sight', () {
      const range = (low: 3.0, likely: 3.4, high: 3.6);
      expect(LineReach.of(range, 2), LineReach.safe);
      expect(LineReach.of(range, 3.4), LineReach.likely);
      expect(LineReach.of(range, 3.5), LineReach.possible);
      expect(LineReach.of(range, 3.7), LineReach.beyond);
      // As it is shown.
      expect(LineReach.of(exactly(3.4951), 3.5), LineReach.safe);
    });

    test('signs', () {
      expect([signed(0.041), signed(-0.12), signed(-0.001)],
          ['+0.04', '−0.12', '0.00']);
    });
  });

  group('what shaped the CGPA', () {
    test('the courses add up to nothing, each by its credits', () {
      final a = CgpaAnalysis.of(_transcript([
        _course('CSE 1', 4),
        _course('MATH 1', 2),
        _course('CSE 2', 4, credit: 1, name: 'Programming Laboratory'),
      ]));
      // 22 points over 7 credits.
      const cgpa = 22 / 7;
      expect(a.shares.map((s) => s.course.courseCode),
          ['CSE 1', 'CSE 2', 'MATH 1']);
      expect(a.shares.first.share, closeTo(3 * (4 - cgpa) / 7, 1e-9));
      expect(a.shares.fold(0.0, (s, c) => s + c.share), closeTo(0, 1e-9));
      expect(a.subjects.map((g) => (g.name, g.average, g.courses)),
          [('CSE', 4.0, 2), ('MATH', 2.0, 1)]);
      expect(a.kinds.map((g) => (g.name, g.average)),
          [('Labs', 4.0), ('Theory', 3.0)]);
    });

    test('a retake is compared with the first grade, whatever the order', () {
      final a = CgpaAnalysis.of(_transcript([
        _course('MATH 1', 3, term: '261'),
        _course('MATH 1', 1, term: '251'),
        _course('MATH 1', 0, term: '243'),
        _course('CSE 1', 4),
      ]));
      final (:first, :latest, :change) = a.retakes.single;
      expect((first.point, latest.point), (0, 3));
      expect(change, closeTo(1.5, 1e-9));
      expect(a.retakeChange, closeTo(1.5, 1e-9));
    });

    test('credits are held against the GPA from five trimesters on', () {
      List<TrimesterGpa> gpas(int n, {bool same = false}) => [
            for (var i = 0; i < n; i++)
              TrimesterGpa(
                  trimester: '${24 + i ~/ 3}${i % 3 + 1}',
                  gpa: 3,
                  credit: same ? 9 : 9.0 + i),
          ];
      final courses = [_course('CSE 1', 3)];
      bool loads(List<TrimesterGpa> g) =>
          CgpaAnalysis.of(_transcript(courses, gpas: g)).hasLoads;
      expect(loads(gpas(4)), isFalse);
      expect(loads(gpas(5)), isTrue);
      expect(loads(gpas(5, same: true)), isFalse);
    });

    test('the long history adds up, as on UCAM', () {
      final t = Transcript(longHistory);
      expect(t.cgpaWith(const []), closeTo(longHistory.cgpa!, 0.0051));
      expect(CgpaAnalysis.of(t).retakes, hasLength(2));
    });
  });

  group('retakes and plans', () {
    ProviderContainer container() {
      final c = ProviderContainer(overrides: [...testOverrides(), ..._long]);
      addTearDown(c.dispose);
      return c;
    }

    test('half price counts twice in the order', () {
      final options = container().read(retakeOptionsProvider);
      // Taken once: C- in physics. Taken twice, so at full price: C in calculus.
      expect(options.map((o) => (o.key, o.priceShare)), [
        ('PHY2105', 0.5),
        ('CSE2213', 0.5),
        ('MATH2183', 1.0),
        ('CSE3313', 0.5),
      ]);
      expect(options.first.realistic, 3.33);
      expect(options.first.cost(5000), 7500);
    });

    test('a plan without a retake differs from one with it', () async {
      final c = container();
      c.listen(planResultsProvider, (_, __) {});
      c.read(pickedRetakesProvider.notifier).state = {'PHY2105': 4};
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final [a, b] = c.read(planResultsProvider);
      expect(a.term, b.term);
      expect(a.paidCredits, 0);
      expect((b.paidCredits, b.retakenCredits), (1.5, 3));
      expect(b.cgpa!, greaterThan(a.cgpa!));
    });
  });

  group('pages', () {
    testWidgets('the planner shows the range once the CGPA is shown',
        (tester) async {
      await pumpPage(tester, const GpaPage(),
          size: const Size(390, 5000),
          overrides: [
            ..._long,
            markCourseProvider.overrideWith((ref, key) async => CourseMarks(
                    course: key.course,
                    components: const [
                      MarkComponent(name: 'Mid', obtained: 24, max: 30)
                    ])),
            markCoursesProvider.overrideWith((ref, _) async => const [
                  TrimesterOption(value: 'CSE 3421', label: 'CSE 3421: SE (A)')
                ]),
          ]);
      expect(find.textContaining('80% so far · C+ to A-'), findsOneWidget);
      // Two theory courses, a lab and the project.
      expect(find.textContaining('No marks yet · usually'), findsNWidgets(4));
      expect(find.text('Lines that matter'), findsOneWidget);
      expect(find.text('C in the project'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
      expect(find.text('if it goes worse'), findsNothing);
      await tester.tap(find.byIcon(AppIcons.visibility).first);
      await settle(tester);
      expect(find.text('if it goes worse'), findsOneWidget);
      expect(find.text('Hidden'), findsNothing);
    });

    testWidgets('a retake can be chosen, graded and left out again',
        (tester) async {
      await pumpPage(tester, const RetakesPage(),
          size: const Size(390, 5000), overrides: _long);
      expect(find.text('Choose courses first'), findsOneWidget);
      await tester.tap(find.text('Physics'));
      await settle(tester);
      expect(find.text('Compare plans'), findsOneWidget);
      expect(find.text('৳ 8,288'), findsOneWidget);
      await tester.tap(find.byType(ChoiceMenu<double>));
      await settle(tester);
      await tester.tap(find.widgetWithText(MenuItemButton, 'D'));
      await settle(tester);
      expect(find.textContaining('not better than your C-'), findsOneWidget);
      await tester.tap(find.text('Physics'));
      await settle(tester);
      expect(find.byType(ChoiceMenu<double>), findsNothing);
    });

    testWidgets('a plan changes on its own', (tester) async {
      await pumpPage(tester, pages['compare']!(),
          size: const Size(390, 5000), overrides: _long);
      expect(find.text('Plan C'), findsOneWidget);
      List<double?> grades() => [
            for (final m in tester
                .widgetList<ChoiceMenu<double?>>(
                    find.byType(ChoiceMenu<double?>))
                .take(3))
              m.value
          ];
      final before = grades();
      await tester.tap(find.byType(ChoiceMenu<double?>).at(1));
      await settle(tester);
      await tester.tap(find.widgetWithText(MenuItemButton, 'D+'));
      await settle(tester);
      expect(grades(), [before[0], 1.33, before[2]]);
      await tester.tap(find.text('Remove Plan C'));
      await settle(tester);
      expect(find.text('Plan C'), findsNothing);
      expect(find.text('Add Plan C'), findsOneWidget);
    });

    for (final (name, size) in const [
      ('small phone', Size(320, 6000)),
      ('phone', Size(390, 6000)),
      ('tablet', Size(800, 5000)),
      ('desktop', Size(1440, 4000)),
    ]) {
      testWidgets('a long history lays out on a $name', (tester) async {
        for (final page in ['gpa shown', 'retakes', 'compare', 'shaped']) {
          for (final scale in [1.0, 1.3]) {
            await pumpPage(tester, pages[page]!(),
                size: size, textScale: scale, overrides: _long);
            expect(tester.takeException(), isNull, reason: '$page at $scale');
          }
        }
        expect(find.text('Credits and GPA'), findsOneWidget);
        await tester.tap(find.textContaining('in between'));
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('in between'), findsNothing);
      });
    }

    testWidgets('without grades there is nothing to analyse', (tester) async {
      await pumpPage(tester, const ShapedPage(), overrides: [
        courseHistoryProvider.overrideWith(
            (ref) => FixedResource(ref, const CourseHistoryData())),
      ]);
      expect(find.text('No grades yet'), findsOneWidget);
    });
  });
}
