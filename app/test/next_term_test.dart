import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/advising_model.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/academics/exam_slots_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/plan/exam_clashes.dart';
import 'package:open_campus/features/plan/next_term.dart';
import 'package:open_campus/features/plan/next_term_page.dart';
import 'package:open_campus/features/plan/prerequisites.dart';
import 'package:open_campus/features/plan/transcript.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

ExamSheetCourse _exam(String code, List<(int, int)> slots,
        {bool onlyFinal = false}) =>
    ExamSheetCourse(
        code: code,
        slots: [for (final (day, slot) in slots) (day: day, slot: slot)],
        onlyFinal: onlyFinal);

ExamSheet _sheet(String? trimester, List<ExamSheetCourse> courses,
        {int second = 705}) =>
    ExamSheet(
      label: 'Routine',
      url: '',
      trimester: trimester,
      times: [
        (start: 540, end: 660),
        (start: second, end: second + 120),
        (start: 870, end: 990),
      ],
      courses: courses,
    );

HistoryCourse _taken(String code, String term, double point,
        {String? grade, bool running = false}) =>
    HistoryCourse(
        courseCode: code,
        courseName: code,
        trimester: term,
        credit: 3,
        grade: grade,
        point: running ? null : point,
        isRunning: running);

Transcript _transcript(List<HistoryCourse> courses,
        {String program = 'BSCSE', double? completed}) =>
    Transcript(CourseHistoryData(
        program: program, courses: courses, completedCredits: completed));

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('exam clashes', () {
    ExamPlan plan(List<ExamSheet> sheets, {Iterable<String> mine = const []}) =>
        ExamPlan.of(ExamSlotsData(sheets: sheets), 271, mine: mine);

    test('are told by how certain they are', () {
      final exams = plan([
        _sheet('Spring 2027', [
          _exam('CSE 1', [(1, 1)]),
          _exam('CSE 2', [(1, 1)]),
          _exam('CSE 3', [(1, 1)], onlyFinal: true),
          _exam('CST 4', [(1, 1), (1, 2)]),
          _exam('CSE 5', [(1, 2)]),
        ]),
      ]);
      expect(exams.between('CSE1', 'CSE2')?.kind, ClashKind.both);
      expect(exams.between('CSE1', 'CSE3')?.kind, ClashKind.finals);
      expect(exams.between('CSE1', 'CST4')?.kind, ClashKind.possible);
      expect(exams.between('CSE1', 'CSE5'), isNull);
      expect(exams.between('CSE1', 'CSE1'), isNull);
      expect(exams.clashes(['CST4', 'CSE1', 'CSE2']).map((c) => c.kind),
          [ClashKind.both, ClashKind.possible, ClashKind.possible]);
    });

    test('are never said to be absent for a course nobody listed', () {
      final exams = plan([
        _sheet('Spring 2027', [
          _exam('CSE 1', [(1, 1)])
        ]),
      ]);
      expect(exams['CSE9'], isNull);
      expect(exams.between('CSE1', 'CSE9'), isNull);
    });

    test('come only from a routine of the trimester being planned', () {
      final sheets = [
        _sheet('Fall 2026', [
          _exam('ENG 1', [(1, 1)])
        ]),
        _sheet(null, [
          _exam('ENG 2', [(1, 1)])
        ]),
      ];
      expect(plan(sheets).sheets, isEmpty);
      expect(plan(sheets)['ENG1'], isNull);
      expect(ExamPlan.of(ExamSlotsData(sheets: sheets), null).sheets, isEmpty);
    });

    test('take the time from the student’s own department', () {
      final sheets = [
        _sheet('Spring 2027', second: 690, [
          _exam('ENG 1', [(1, 2)]),
          _exam('EEE 1', [(2, 2)]),
        ]),
        _sheet('Spring 2027', [
          _exam('ENG 1', [(1, 2)]),
          _exam('CSE 1', [(3, 2)]),
          _exam('CSE 2', [(4, 2)]),
        ]),
      ];
      expect(plan(sheets, mine: ['ENG1', 'CSE1', 'CSE2'])['ENG1']!.time?.start,
          705);
      expect(plan(sheets, mine: ['ENG1', 'EEE1', 'EEE2'])['ENG1']!.time?.start,
          690);
      expect(plan(sheets)['EEE1']!.time?.start, 690);
    });

    test('sheets that disagree about a slot leave it open', () {
      final exams = plan([
        _sheet('Spring 2027', [
          _exam('ENG 1', [(1, 2)])
        ]),
        _sheet('Spring 2027', [
          _exam('ENG 1', [(2, 2)])
        ]),
      ]);
      expect(exams['ENG1']!.slot, isNull);
      expect(exams['ENG1']!.time, isNull);
    });

    test('days with several exams are in the order of the day', () {
      final exams = plan([
        _sheet('Spring 2027', [
          _exam('CSE 1', [(3, 3)]),
          _exam('CSE 2', [(3, 1)]),
          _exam('CSE 3', [(4, 1)]),
          _exam('CSE 4', [(5, 1)]),
          _exam('CSE 5', [(5, 1)]),
        ]),
      ]);
      expect(
          exams.busyDays(['CSE1', 'CSE2', 'CSE3', 'CSE4', 'CSE5']),
          {
            3: ['CSE2', 'CSE1'],
          },
          reason: 'day 5 is a clash, not a busy day');
    });
  });

  group('the courses to choose from', () {
    final transcript = _transcript([
      _taken('CSE 1', '261', 2.33, grade: 'C+'),
      _taken('CSE 2', '261', 3.0, grade: 'B'),
      _taken('CSE 3', '261', 0, grade: 'F'),
      _taken('CSE 4', '262', 0, grade: 'W'),
      _taken('CSE 5', '261', 1, grade: 'D'),
      _taken('CSE 5', '263', 0, running: true),
      _taken('CSE 6', '261', 0, grade: 'W'),
      _taken('CSE 6', '262', 4, grade: 'A'),
      _taken('CSE 7', '263', 0, running: true),
    ]);
    final next = NextTerm.of(
        AdvisingData.fromJson({
          'taken': [
            {'code': 'CSE 4', 'title': 'Withdrawn before', 'credit': 3},
            {'code': 'CSE 7', 'title': 'Taken now', 'credit': 3},
          ],
          'offered': [
            {'code': 'CSE4', 'title': 'The same', 'credit': 3},
            {'code': 'CSE 8', 'title': 'New', 'credit': 3},
          ],
        }),
        transcript);

    test('have the retakes that UCAM’s list leaves out', () {
      List<String> of(CourseSource s) => [for (final c in next.from(s)) c.key];
      expect(of(CourseSource.chosen), ['CSE4']);
      expect(of(CourseSource.offered), ['CSE8']);
      expect(of(CourseSource.retake), ['CSE3', 'CSE1'],
          reason: 'below a B, not running, the worst first');
    });

    test('are half price the second time, also after a withdrawal', () {
      expect(next.courses['CSE4']!.cost(1000), 1500);
      expect(next.courses['CSE4']!.fee.waivable, isFalse);
      expect(next.courses['CSE8']!.cost(1000), 3000);
      expect(next.courses['CSE8']!.priceNote, isNull);
    });

    test('are empty without pre-advising, whatever was taken before', () {
      expect(NextTerm.of(const AdvisingData(), transcript).isOpen, isFalse);
      expect(next.isOpen, isTrue);
    });
  });

  group('prerequisites', () {
    test('are missing until they are passed', () {
      final t = _transcript([
        _taken('CSE 3711', '261', 0, grade: 'F'),
        _taken('CSE 4509', '263', 0, running: true),
        _taken('CSE 1111', '261', 2, grade: 'C'),
      ]);
      final missing = missingBefore('CSE4531', t)!;
      expect(missing.courses, ['CSE 3711', 'CSE 4509']);
      expect(missing.running, {'CSE 4509'});
      expect(missingBefore('CSE2215', t), isNull);
      expect(missingBefore('XYZ1', t), isNull);
    });

    test('can be a number of credits', () {
      expect(missingBefore('CSE4000A', _transcript([], completed: 84))!.credits,
          85);
      expect(missingBefore('CSE4000A', _transcript([], completed: 85)), isNull);
      expect(missingBefore('CSE4000A', _transcript([])), isNull,
          reason: 'unknown');
    });

    test('are those of CSE only', () {
      for (final (program, known) in [
        ('B.Sc. in Computer Science & Engineering', true),
        ('BSCSE', true),
        ('B.Sc. in Data Science', false),
        ('BSEEE', false),
        ('BBA', false),
      ]) {
        expect(missingBefore('CSE1111', _transcript([], program: program)),
            known ? isNotNull : isNull,
            reason: program);
      }
    });
  });

  group('the page', () {
    const tall = Size(390, 5000);

    testWidgets('shows the clash, the busy day and what isn’t known',
        (tester) async {
      await pumpPage(tester, pages['next term']!(), size: tall);
      expect(find.text('Exams at the same time'), findsOneWidget);
      expect(
          find.textContaining('Software Engineering and Electrical Circuits: '
              'mid-term and final, both on Day 5, 2:30 – 4:30 PM'),
          findsOneWidget);
      expect(find.text('3 exams on Day 5'), findsOneWidget);
      expect(find.text('Exam time not known: Intensive English II.'),
          findsOneWidget,
          reason: 'the English routine is of another trimester');
      expect(find.text('Only a final exam: Physics.'), findsOneWidget);
      expect(find.textContaining('read on 20 May'), findsOneWidget);
      expect(find.text('Software Engineering may not be open to you yet'),
          findsOneWidget);
      expect(find.text('Intensive English II may not be open to you yet'),
          findsNothing,
          reason: 'taken before');
      expect(find.text('Exam Routine BA in English Spring 2026'), findsNothing);
    });

    testWidgets('says what a course would clash with before it is picked',
        (tester) async {
      await pumpPage(tester, const NextTermPage(), size: tall);
      expect(find.text('Exams at the same time'), findsNothing);
      expect(
          find.text('Same exam time as Software Engineering'), findsOneWidget);
      await tester.tap(find.text('Electrical Circuits'));
      await settle(tester);
      expect(find.text('Exams at the same time'), findsOneWidget);
    });

    testWidgets('only says none when every exam is known', (tester) async {
      await pumpPage(tester, const NextTermPage(), size: tall);
      expect(find.text('None'), findsOneWidget);
      await tester.tap(find.text('Intensive English II'));
      await settle(tester);
      expect(find.text('None'), findsNothing);
      expect(find.text('None known'), findsOneWidget);
    });

    testWidgets('does not call unknown exams free of clashes', (tester) async {
      await pumpPage(tester, const NextTermPage(), size: tall, overrides: [
        examSlotsProvider.overrideWith((ref) async => const ExamSlotsData()),
      ]);
      expect(find.textContaining('no exam clashes'), findsNothing);
      expect(find.text('None'), findsNothing);
      expect(find.textContaining('clashes aren’t known'), findsOneWidget);
    });

    testWidgets('still works when the exams can’t be loaded', (tester) async {
      await pumpPage(tester, const NextTermPage(), size: tall, overrides: [
        examSlotsProvider.overrideWith((ref) => Future.error('No answer.')),
      ]);
      expect(find.text('Couldn’t load the exam routines'), findsOneWidget);
      expect(find.text('You chose in pre-advising'), findsOneWidget);
      expect(find.textContaining('no exam clashes'), findsNothing);
    });

    testWidgets('hands the courses to the planner', (tester) async {
      await pumpPage(tester, pages['next term']!(), size: tall);
      await tester.tap(find.text('Plan the week with these'));
      await settle(tester);
      expect(find.text('No sections for Physics and Intensive English II'),
          findsOneWidget);
      expect(find.text('Electrical Circuits'), findsOneWidget);
    });
  });
}
