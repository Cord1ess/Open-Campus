import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/course_code.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/courses/course_page.dart';
import 'package:open_campus/features/courses/course_standing.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/plan/curriculum.dart';
import 'package:open_campus/features/plan/degree_map.dart';
import 'package:open_campus/features/plan/gpa_state.dart';
import 'package:open_campus/features/plan/scholarship.dart';
import 'package:open_campus/features/plan/scholarship_page.dart';
import 'package:open_campus/features/plan/transcript.dart';
import 'package:open_campus/features/plan/withdraw.dart';
import 'package:open_campus/features/plan/withdraw_page.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

AcademicCalendarData _calendar(List<(String, String)> events,
        {String term = 'Spring 2026'}) =>
    AcademicCalendarData.fromJson({
      'calendars': [
        {
          'term': term,
          'program': 'Undergraduate',
          'events': [
            for (final (event, date) in events)
              {'event': event, 'start_date': date},
          ],
        },
      ],
    });

/// The wordings UIU used from Fall 2025 to Fall 2026.
const _dates = [
  ('Last day of Grade Submission for Project/ Thesis', '2026-03-10'),
  ('Mid-Term Exam', '2026-04-18'),
  ('Last Date for Course Withdrawal', '2026-05-04'),
  ('Final Exam', '2026-06-21'),
];

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const tall = Size(390, 5000);

  group('the scholarship', () {
    test('is judged by GPA, credits and incomplete courses', () {
      final terms = ScholarshipTerm.of(CourseHistoryData.fromJson({
        'trimester_gpas': [
          {'trimester': '251', 'credit': 9, 'gpa': 3.5},
          {'trimester': '252', 'credit': 12, 'gpa': 3.49},
          {'trimester': '253', 'credit': 8, 'gpa': 4.0},
          {'trimester': '261', 'credit': 12, 'gpa': 3.9},
        ],
        'courses': [
          {'trimester': '261', 'course_code': 'CSE 1', 'grade': 'I'},
        ],
      }));
      expect([for (final t in terms) t.result.name],
          ['Spring 2026', 'Fall 2025', 'Summer 2025', 'Spring 2025']);
      expect([for (final t in terms) t.met], [false, false, false, true]);
      expect(terms.first.incomplete, isTrue);
      expect(terms[1].hasCredits, isFalse);
      expect(terms[2].hasGpa, isFalse);
    });

    test('has rules for students from Spring 2025 on', () {
      expect(hasScholarshipRules('0112520001'), isTrue);
      expect(hasScholarshipRules('0112330123'), isFalse);
      expect(hasScholarshipRules('X'), isNull);
      expect(hasScholarshipRules(null), isNull);
    });

    testWidgets('promises nothing and says for whom it is', (tester) async {
      await pumpPage(tester, const ScholarshipPage(), size: tall);
      expect(find.text('Other rules may apply to you'), findsOneWidget,
          reason: 'admitted in Fall 2022 or before');
      expect(find.text('Not known'), findsOneWidget, reason: 'the rank');
      expect(find.text('Enough'), findsOneWidget, reason: '9 credits');
      expect(find.text('1 of 2 met both'), findsOneWidget);
      expect(find.textContaining('you will get'), findsNothing);
    });
  });

  group('the time to withdraw', () {
    test('is from the mid-term exams to the last day', () {
      final w = _calendar(_dates).calendars.single.withdrawal!;
      expect(w.from, DateTime(2026, 4, 18));
      expect(w.deadline, DateTime(2026, 5, 4));
      expect(w.until, w.deadline);
    });

    test('lasts to the finals when UIU names no day, and is not guessed', () {
      final without = [_dates[1], _dates[3]];
      final w = _calendar(without).calendars.single.withdrawal!;
      expect(w.deadline, isNull);
      expect(w.until, DateTime(2026, 6, 21));
      expect(_calendar([_dates[2]]).calendars.single.withdrawal, isNull);
    });

    for (final (day, shown) in [
      (DateTime(2026, 4, 17, 12), false),
      (DateTime(2026, 4, 18, 8), true),
      (DateTime(2026, 5, 4, 23), true),
      (DateTime(2026, 5, 5, 1), false),
    ]) {
      testWidgets('on $day a course ${shown ? 'offers' : 'hides'} the question',
          (tester) async {
        await pumpPage(tester, const CoursePage(code: 'CSE 3521'),
            size: tall,
            overrides: [
              clockProvider.overrideWithValue(() => day),
              academicCalendarProvider
                  .overrideWith((ref) => FixedResource(ref, _calendar(_dates))),
            ]);
        expect(find.text('Withdraw or stay?'),
            shown ? findsOneWidget : findsNothing);
        if (!shown) return;
        expect(find.text('You can withdraw until 4 May'), findsOneWidget);
        await tester.tap(find.text('Withdraw or stay?'));
        await settle(tester);
        expect(find.byType(WithdrawPage), findsOneWidget);
        expect(find.text('Stay and fail'), findsOneWidget);
      });
    }

    testWidgets('a course of an earlier trimester never asks', (tester) async {
      await pumpPage(tester, const CoursePage(code: 'EEE 2113', term: 253),
          size: tall,
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 4, 20)),
            academicCalendarProvider
                .overrideWith((ref) => FixedResource(ref, _calendar(_dates))),
          ]);
      expect(find.text('Withdraw or stay?'), findsNothing);
    });
  });

  group('marks', () {
    test('a typed mark is added to what UCAM has', () {
      const known = CourseStanding(18, 20);
      final s = withMark(known, 12, 30)!;
      expect((s.got, s.outOf), (30, 50));
      expect(withMark(null, 12, 30)!.left, 70);
      expect(withMark(null, 31, 30), isNull);
      expect(withMark(null, 0, 0), isNull);
      expect(withMark(known, 40, 90), isNull, reason: '110 marks in all');
    });

    test('what it takes to pass', () {
      expect(const CourseStanding(20, 50).toPass, 35);
      expect(const CourseStanding(20, 50).canPass, isTrue);
      expect(const CourseStanding(4, 50).canPass, isFalse);
      expect(const CourseStanding(5, 50).canPass, isTrue);
      expect(const CourseStanding(60, 70).toPass, 0);
    });

    test('the mid-term is found by its name', () {
      CourseMarks marks(String name, double? got) => CourseMarks.fromJson({
            'components': [
              {'name': name, 'obtained': got, 'max': 30},
            ],
          });
      expect(hasMidMark(marks('Mid-term Exam', 20)), isTrue);
      expect(hasMidMark(marks('Midterm', 0)), isTrue);
      expect(hasMidMark(marks('Mid Term', null)), isFalse);
      expect(hasMidMark(marks('Class Tests', 20)), isFalse);
      expect(hasMidMark(null), isFalse);
    });
  });

  group('the three endings', () {
    WithdrawChoice choice(List<Map<String, Object?>> earlier) {
      final transcript = Transcript(CourseHistoryData.fromJson({
        'courses': [
          {
            'trimester': '261',
            'course_code': 'CSE 3521',
            'credit': 3,
            'is_running': true,
          },
          {
            'trimester': '251',
            'course_code': 'ENG 1011',
            'credit': 3,
            'grade': 'A',
            'point': 4.0,
          },
          ...earlier,
        ],
      }));
      return WithdrawChoice.of(
        transcript,
        transcript.running('CSE3521')!,
        passPoint: 3,
        others: const [(code: 'EEE 2113', credits: 3, point: 2)],
        otherCredits: 7,
      );
    }

    Map<String, Object?> attempt(String term, String grade, double point) => {
          'trimester': term,
          'course_code': 'CSE 3521',
          'credit': 3,
          'grade': grade,
          'point': point,
        };

    test('of a first attempt', () {
      final c = choice(const []);
      expect([c.pass.term, c.fail.term, c.withdraw.term], [2.5, 1, 2]);
      expect(c.pass.cgpa, 3);
      expect(c.fail.cgpa, 2);
      expect(c.withdraw.cgpa, 3);
      expect([c.pass.credits, c.fail.credits, c.withdraw.credits], [10, 10, 7]);
      expect(c.pass.hasScholarshipCredits, isTrue);
      expect(c.withdraw.hasScholarshipCredits, isFalse);
      expect([c.pass.nextShare, c.fail.nextShare, c.withdraw.nextShare],
          [null, 0.5, 0.5]);
    });

    test('of a second one: the next is full price', () {
      for (final before in [
        attempt('253', 'F', 0),
        attempt('253', 'W', 0),
      ]) {
        final c = choice([before]);
        expect([c.pass.nextShare, c.fail.nextShare, c.withdraw.nextShare],
            [null, 1, 1]);
      }
    });

    test('withdrawing keeps an earlier grade, failing replaces it', () {
      final c = choice([attempt('253', 'B', 3)]);
      expect(c.withdraw.cgpa, 3, reason: 'A, B and the C to come');
      expect(c.fail.cgpa, 2);
    });
  });

  test('the courses that wait, those right after it first', () {
    final transcript = Transcript(longHistory);
    final map = DegreeMap.of(Curriculum.withCredits(138)!, transcript);
    List<String> waiting(String code) => [
          for (final c
              in waitingFor(map, transcript, normalizeCourseCode(code)))
            c.code,
        ];
    expect(waiting('CSE 4000A'), ['CSE 4000B', 'CSE 4000C']);
    expect(waiting('CSE 3422'), isEmpty);
    expect(waiting('CSE 2217'), isEmpty, reason: 'it is passed');
    // CSE 3421 and PMG 4101 come after it, but the first runs already.
    expect(waiting('CSE 3411'), contains('PMG 4101'));
    expect(waiting('CSE 3411'), isNot(contains('CSE 3421')));
  });

  group('the page', () {
    const page = WithdrawPage(code: 'CSE 3521');
    final listed = markCoursesProvider.overrideWith((ref, _) async =>
        const [TrimesterOption(value: '1', label: 'CSE 3521: Databases (A)')]);

    testWidgets('compares passing, failing and leaving', (tester) async {
      await pumpPage(tester, page, size: tall, overrides: [listed]);
      // 41.5 of 50 so far.
      expect(find.text('13.5 of 50'), findsOneWidget);
      expect(find.text('Nothing more'), findsOneWidget);
      expect(find.text('৳ 8,288'), findsNWidgets(2), reason: '3 × 5,525 / 2');
      expect(find.text('Withdrawing leaves too few credits'), findsOneWidget);
      expect(find.text('Your mid-term mark'), findsNothing);
      expect(find.text('••••'), findsNWidgets(3), reason: 'the CGPAs');
      expect(find.text('To finish with'), findsOneWidget);
    });

    testWidgets('takes a mid-term mark UCAM does not have', (tester) async {
      await pumpPage(tester, page, size: tall, overrides: [
        listed,
        markCourseProvider.overrideWith((ref, key) async => null),
      ]);
      expect(find.text('No marks to go by yet'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Got'), '9');
      await tester.enterText(find.widgetWithText(TextField, 'Out of'), '30');
      await settle(tester, 3);
      expect(find.text('46 of 70'), findsOneWidget);
      expect(find.text('30%'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Got'), '40');
      await settle(tester, 3);
      expect(find.textContaining('These don’t fit'), findsOneWidget);
      expect(find.text('No marks to go by yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final stored = await SharedPreferences.getInstance();
      expect(stored.getKeys(), isEmpty, reason: 'it is not saved');
    });

    for (final size in const [Size(320, 5000), Size(1440, 3000)]) {
      testWidgets('fits ${size.width} wide with large text and the field',
          (tester) async {
        await pumpPage(tester, page, size: size, textScale: 1.3, overrides: [
          listed,
          markCourseProvider.overrideWith((ref, key) async => throw 'down'),
        ]);
        expect(find.text('Your mid-term mark'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('says so when passing is out of reach', (tester) async {
      await pumpPage(tester, page, size: tall, overrides: [
        listed,
        markCourseProvider
            .overrideWith((ref, key) async => CourseMarks.fromJson({
                  'components': [
                    {'name': 'Mid Term', 'obtained': 10, 'max': 60},
                  ],
                })),
      ]);
      expect(find.text('Out of reach'), findsOneWidget);
      expect(find.text('To finish with'), findsNothing);
    });

    testWidgets('a course that does not run has nothing to compare',
        (tester) async {
      await pumpPage(tester, const WithdrawPage(code: 'PHY 2105'), size: tall);
      expect(find.text('Not among your running courses'), findsOneWidget);
    });
  });

  test('the likely pass is at least a D', () {
    expect(likelyPass(const CourseStanding(10, 50), null), 1);
    expect(likelyPass(const CourseStanding(45, 50), null), 4);
    expect(likelyPass(null, (low: 2, likely: 3, high: 4)), 3);
    expect(gradeOf(longHistory.courses.first, 4).point, 4);
  });
}
