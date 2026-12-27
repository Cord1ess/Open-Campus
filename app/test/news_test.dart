import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/auth/session_state.dart';
import 'package:open_campus/core/providers.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/dashboard/models.dart';
import 'package:open_campus/features/dashboard/notices_model.dart';
import 'package:open_campus/features/home/whats_new.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart' as fake;
import 'support/page_fixtures.dart';

AttendanceData _attendance(int absent, int held, {String section = 'A'}) =>
    AttendanceData.fromJson({
      'courses': [
        {
          'course_code': 'CSE 3521',
          'title': 'Databases',
          'section': section,
          'absent': absent,
          'present': held - absent,
          'total_held': held,
        },
      ],
    });

HomeSummary _home({
  double? paid = 1000,
  double billed = 5000,
  double waived = 0,
  double balance = 4000,
  String term = '263',
  List<(String, String, String)> classes = const [
    ('Sunday', 'CSE 3521', '08:30 AM'),
  ],
  String section = 'A',
}) =>
    HomeSummary.fromJson({
      'current_term': {'code': term},
      'total_paid': paid,
      'total_billed': billed,
      'total_waived': waived,
      'current_balance': balance,
      'routine': [
        for (final (day, code, start) in classes)
          {
            'day': day,
            'course_code': code,
            'title': 'Course $code',
            'section': section,
            'start': start,
          },
      ],
    });

void main() {
  Iterable<String> titles(List<News> news) => news.map((n) => n.title);

  group('attendance', () {
    test('new absences and ones that were taken back', () {
      final more = attendanceNews(_attendance(1, 8), _attendance(3, 10));
      expect(titles(more), ['2 new absences in Databases']);
      expect(more.single.detail, 'You missed 3 of 10 classes');
      expect(titles(attendanceNews(_attendance(2, 8), _attendance(1, 8))),
          ['1 absence taken back in Databases']);
    });

    test('a class that was attended is no news', () {
      expect(attendanceNews(_attendance(1, 8), _attendance(1, 9)), isEmpty);
    });

    test('another section or trimester is not compared', () {
      expect(attendanceNews(_attendance(1, 8), _attendance(3, 9, section: 'B')),
          isEmpty);
      expect(attendanceNews(_attendance(1, 20), _attendance(2, 3)), isEmpty);
    });
  });

  group('grades and results', () {
    CourseHistoryData history(String? grade) => CourseHistoryData.fromJson({
          'courses': [
            {
              'trimester': '263',
              'course_code': 'CSE 3521',
              'course_name': 'Databases',
              'grade': grade,
              'is_running': grade == null,
            },
          ],
        });

    test('a final grade, and one that was corrected', () {
      final first = gradeNews(history(null), history('B+')).single;
      expect(
          (first.title, first.detail), ('B+ in Databases', 'Your final grade'));
      expect(gradeNews(history('B'), history('B+')).single.detail,
          'It was B before');
      expect(gradeNews(history('B'), history('B')), isEmpty);
      expect(gradeNews(const CourseHistoryData(), history('B')), isEmpty,
          reason: 'nothing to compare it with');
    });

    test('a result is announced without the hidden figure', () {
      ResultsData results(List<double> gpas) => ResultsData.fromJson({
            'semesters': [
              for (final (i, g) in gpas.indexed)
                {'year': 2025 + i, 'semester': 'Fall', 'gpa': g, 'cgpa': g},
            ],
          });
      expect(titles(resultNews(results([]), results([3.58]))),
          ['Your result of Fall 2025 is out']);
      expect(titles(resultNews(results([3.5]), results([3.58, 3.7]))), [
        'Your GPA of Fall 2025 changed',
        'Your result of Fall 2026 is out',
      ]);
    });
  });

  group('money', () {
    test('payments, fees and waivers', () {
      expect(titles(homeNews(_home(), _home(paid: 3000, balance: 2000))),
          ['Your payment of ৳ 2,000 arrived']);
      final both =
          homeNews(_home(), _home(billed: 9000, waived: -1500, balance: 0));
      expect(titles(both), [
        '৳ 4,000 added to your bill',
        'A waiver of ৳ 1,500 was entered',
      ]);
      expect(both.first.detail, 'Nothing open on your bill');
    });

    test('a figure UCAM leaves out is not a change', () {
      expect(homeNews(_home(), _home(paid: null)), isEmpty);
      expect(homeNews(_home(paid: null), _home()), isEmpty);
    });
  });

  group('the week', () {
    test('new times, another section, a new course and one that left', () {
      expect(
          titles(homeNews(
              _home(),
              _home(classes: const [
                ('Monday', 'CSE 3521', '08:30 AM'),
              ]))),
          ['New class times for Course CSE 3521']);
      expect(titles(homeNews(_home(), _home(section: 'C'))),
          ['Another section of Course CSE 3521']);
      expect(
          titles(homeNews(
              _home(),
              _home(classes: const [
                ('Sunday', 'EEE 2113', '08:30 AM'),
              ]))),
          [
            'Course EEE 2113 is on your week now',
            'Course CSE 3521 left your week',
          ]);
    });

    test('a new trimester or an empty week says nothing', () {
      const other = [('Monday', 'EEE 2113', '08:30 AM')];
      expect(homeNews(_home(), _home(term: '271', classes: other)), isEmpty);
      expect(homeNews(_home(), _home(classes: const [])), isEmpty);
    });
  });

  test('new notices are taken together', () {
    NoticesData notices(int n) => NoticesData.fromJson({
          'notices': [
            for (var i = n; i > 0; i--) {'notice_id': '$i', 'title': 'No. $i'},
          ],
        });
    expect(titles(noticeNews(notices(1), notices(2))), ['No. 2']);
    final many = noticeNews(notices(1), notices(6)).single;
    expect(
        (many.title, many.detail), ('5 new notices', 'No. 6 · No. 5 · No. 4'));
    expect(noticeNews(notices(3), notices(2)), isEmpty);
  });

  group('the list', () {
    test('stays compared with the first copy until it was read', () {
      final news = NewsController();
      addTearDown(news.dispose);
      void saw(int absent, int held) =>
          news.saw(_attendance(absent, held), attendanceNews);
      saw(0, 5);
      expect(news.state, isEmpty);
      saw(1, 6);
      saw(2, 7);
      expect(titles(news.state), ['2 new absences in Databases']);
      saw(0, 7);
      expect(news.state, isEmpty, reason: 'all taken back');
      saw(1, 8);
      news.clear();
      expect(news.state, isEmpty);
      saw(2, 9);
      expect(titles(news.state), ['1 new absence in Databases']);
    });

    test('compares the copy of the last visit, and goes with the student',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      fake.setStorage(
          prefs: fake.cachedHome('A'), secure: fake.storedToken('A'));
      final backend = fake.FakeBackend();
      backend.onRequest = (r) => r.path == '/student/notices'
          ? (
              200,
              {
                'notices': [
                  {'notice_id': '1', 'title': 'First'},
                ],
              }
            )
          : null;
      final c = fake.container(backend);
      addTearDown(c.dispose);
      c.read(authControllerProvider);
      await fake.settle();
      expect(c.read(tokenProvider), isNotNull);
      c.read(newsProvider);
      await c.read(noticesProvider.notifier).load();
      expect(c.read(newsProvider), isEmpty,
          reason: 'there was nothing to compare the first copy with');

      backend.onRequest = (r) => r.path == '/student/notices'
          ? (
              200,
              {
                'notices': [
                  {'notice_id': '2', 'title': 'Second'},
                  {'notice_id': '1', 'title': 'First'},
                ],
              }
            )
          : null;
      final asked = backend.requests.length;
      await c.read(noticesProvider.notifier).load(force: true);
      expect(titles(c.read(newsProvider)), ['Second']);
      expect(backend.requests.length, asked + 1,
          reason: 'it asks for nothing itself');
      final stored = await SharedPreferences.getInstance();
      expect(stored.getKeys().where((k) => k.contains('news')), isEmpty);

      c.read(sessionEpochProvider.notifier).state++;
      expect(c.read(newsProvider), isEmpty);
    });
  });

  group('on Home', () {
    setUpAll(loadAppFonts);
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('nothing new shows nothing', (tester) async {
      await pumpPage(tester, pages['home']!(), size: const Size(390, 4000));
      expect(find.text('What’s new'), findsNothing);
    });

    testWidgets('news opens what it is about and can be put away',
        (tester) async {
      await pumpPage(tester, pages['home with news']!(),
          size: const Size(390, 4000));
      expect(find.text('What’s new'), findsOneWidget);
      expect(find.text('Exam routine published'), findsNothing);
      await tester.tap(find.text('Show 2 more'));
      await settle(tester, 3);
      expect(find.text('Exam routine published'), findsOneWidget);

      await tester.tap(find.text('Your payment of ৳ 10,000 arrived'));
      await settle(tester);
      expect(find.text('What’s new'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Home').first);
      await settle(tester);

      await tester.tap(find.text('Got it'));
      await settle(tester);
      expect(find.text('What’s new'), findsNothing);
      expect(find.byType(ErrorState), findsNothing);
    });
  });
}
