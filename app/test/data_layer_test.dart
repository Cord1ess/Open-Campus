import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/api/api_client.dart';
import 'package:open_campus/core/cache/local_cache.dart';
import 'package:open_campus/core/domain/attendance_rules.dart';
import 'package:open_campus/core/domain/clock.dart';
import 'package:open_campus/core/domain/course_code.dart';
import 'package:open_campus/core/domain/installments.dart';
import 'package:open_campus/core/domain/term_code.dart';
import 'package:open_campus/core/json/json_read.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/common/course_names.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/dashboard/models.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ApiClient', () {
    test('a rate limit carries the time to wait and is not retryable',
        () async {
      final backend = FakeBackend()
        ..onRequest = (_) => (429, {'detail': 'Slow down.'});
      final result = await ApiClient(adapter: backend).login('A', 'pw');
      expect(
          result,
          isA<ApiUnavailable>()
              .having((r) => r.message, 'message', 'Slow down.')
              .having((r) => r.retryable, 'retryable', isFalse)
              .having((r) => r.retryAfter, 'retryAfter', isNotNull));
    });

    test('a public request neither sends the token nor touches the session',
        () async {
      var ended = 0;
      final backend = FakeBackend()..onRequest = (_) => (401, null);
      final client = ApiClient(
          adapter: backend,
          tokenProvider: () => 'secret-token',
          sessionId: () => backend.requests.length, // changes meanwhile
          onUnauthorized: () => ended++);
      final result =
          await client.getJson('/calendar/academic', (j) => j, auth: false);
      expect(result, isA<ApiUnavailable>());
      expect(FakeBackend.tokenOf(backend.requests.single), isNull);
      expect(ended, 0);
    });

    test('an unreadable reply is a failure, not an exception', () async {
      final backend = FakeBackend()..onRequest = (_) => (200, [1, 2]);
      final client = ApiClient(adapter: backend, tokenProvider: () => 't');
      final result = await client.getJson(
          '/student/home', (j) => (j as Map<String, dynamic>).length);
      expect(result, isA<ApiUnavailable<int>>());
      expect(() => result.orThrow, throwsA(isA<ApiException>()));
    });
  });

  group('LocalCache', () {
    final cache = LocalCache();
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('claiming it for another account wipes the previous one\'s data',
        () async {
      await cache.claim('A');
      await cache.put('home', {'name': 'A'});
      await cache.put('section_catalog', {'courses': []}, shared: true);
      expect(await cache.claim('A'), isFalse);
      expect(await cache.get('home'), isNotNull);

      expect(await cache.claim('B'), isTrue);
      expect(await cache.get('home'), isNull);
      expect(await cache.get('section_catalog', shared: true), isNotNull);
    });

    test('data of another student in the same storage is never read', () async {
      // Two browser tabs: one storage, a different student signed in to each.
      final tabA = LocalCache(), tabB = LocalCache();
      await tabA.claim('A');
      await tabB.claim('B');
      await tabA.put('home', {'name': 'A'});
      expect(await tabB.get('home'), isNull);
      expect(await LocalCache().resume('B'), isFalse);
      expect(await LocalCache().resume('A'), isTrue);
    });

    test('nothing is stored for nobody', () async {
      await cache.claim('A');
      await cache.clearStudentData();
      await cache.put('home', {'name': 'A'});
      expect(await cache.resume('A'), isFalse);
    });

    test('entries of older versions, whose owner is unknown, are removed',
        () async {
      SharedPreferences.setMockInitialValues({'oc_cache_home': '{}'});
      await cache.claim('A');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('oc_cache_home'), isFalse);
    });
  });

  group('bill', () {
    test('waivers are positive and reduce the charge they are on', () {
      final item = BillItem.fromJson(
          {'amount': 19500, 'discount': -4875, 'trimester': '2026 Spring'});
      expect(item.waiver, 4875);
      expect(item.netCharge, 14625);
      expect(item.signedAmount, 14625);
      final bill = BillData.fromJson({'total_discount': -123622});
      expect(bill.waived, 123622);
      expect(BillData.fromJson(const {}).waived, isNull);
      expect(HomeSummary.fromJson({'total_waived': '-123,622'}).waived, 123622);
    });

    test('rows of the same day keep UCAM\'s newest-first order', () {
      final bill = BillData.fromJson({
        'items': [
          for (final id in ['c', 'b', 'a'])
            {
              'fee_type': id,
              'amount': 100,
              'trimester': '2026 Spring',
              'date': '25-Feb-26'
            },
          {'fee_type': 'undated', 'amount': 1, 'trimester': '2026 Spring'},
        ],
      });
      expect(bill.statementByTrimester['2026 Spring']!.map((i) => i.feeType),
          ['undated', 'c', 'b', 'a']);
    });

    test('a 300-row statement parses each date once', () {
      final bill = BillData.fromJson({
        'items': [
          for (var i = 0; i < 300; i++)
            {
              'amount': 100,
              'trimester': '2026 Spring',
              'date': '${1 + i % 28}-Feb-26'
            },
        ],
      });
      final watch = Stopwatch()..start();
      bill.statementByTrimester;
      // Was about 1.6 seconds; leave plenty of room for a slow machine.
      expect(watch.elapsedMilliseconds, lessThan(400));
      expect(identical(bill.statementByTrimester, bill.statementByTrimester),
          isTrue);
    });
  });

  group('section catalog', () {
    test('finds courses whichever way the code is written', () {
      final catalog = SectionCatalogData.fromJson({
        'departments': 'none',
        'courses': [
          {'formal_code': 'CSE 1111', 'name': 'first'},
          {'formal_code': 'CSE1111', 'name': 'second'},
        ],
      });
      expect(catalog.courseByCode('cse-1111')?.name, 'first');
      expect(catalog.departments, isEmpty);
      expect(identical(catalog.coursesBySubject, catalog.coursesBySubject),
          isTrue);
    });
  });

  group('models tolerate malformed input', () {
    test('results', () {
      final r = ResultsData.fromJson({
        'latest_cgpa': '3.52',
        'semesters': [
          null,
          {'year': '2026', 'semester': 'Spring', 'gpa': null, 'cgpa': '3.5'},
        ],
      });
      expect(r.latestCgpa, 3.52);
      expect(r.semesters.single.year, 2026);
      expect(r.semesters.single.gpa, 0);
      expect(ResultsData.fromJson({'semesters': 'x'}).semesters, isEmpty);
    });

    test('marks', () {
      final m = CourseMarks.fromJson({
        'course': 'CSE 2217: CSE 2217: Data Structure (A)',
        'components': {'not': 'a list'},
      });
      expect(m.code, 'CSE 2217');
      expect(m.title, 'Data Structure (A)');
      expect(m.components, isEmpty);
    });

    test('course details with gaps', () {
      final empty = CourseDetails.fromJson({});
      expect((empty.rank, empty.teacher), (null, null));
      expect(empty.classes, isEmpty);
      final d = CourseDetails.fromJson({
        'classes': [
          {'date': 'soon', 'status': 'present'},
          {'date': '2026-11-03', 'status': 'late', 'punched_at': '08:41 AM'},
        ],
        'teacher': {
          'name': 'Dr. A',
          'counselling': [
            {
              'day': 'Sunday',
              'times': ['09:00 AM - 10:00 AM', '1:00 PM']
            },
          ],
        },
      });
      expect(d.classes.single.date, DateTime(2026, 11, 3));
      expect(
          d.teacher!.counselling.single.time, '09:00 AM - 10:00 AM, 1:00 PM');
    });

    test('course labels', () {
      expect(splitCourseLabel('CSE 2217: CSE 2217: Data Structure (A) 3.00'),
          ('CSE 2217', 'Data Structure (A)'));
      expect(splitCourseLabel('MATH 2183: Calculus 2'),
          ('MATH 2183', 'Calculus 2'));
      expect(splitCourseLabel('CSE 2217'), ('CSE 2217', null));
    });

    test('readers', () {
      expect(readDouble('1,234.5'), 1234.5);
      expect(readDouble(true), isNull);
      expect(readInt('12'), 12);
      expect(readInt(double.nan), isNull);
      expect(readText('  '), isNull);
      expect(readObject('x', (j) => j), isNull);
    });
  });

  group('shared rules', () {
    test('termCode orders terms however they are written', () {
      expect(termCode('[261] Spring 2026'), 261);
      expect(termCode('2026 Spring'), 261);
      expect(termCode('Summer 2026'), 262);
      expect(termCode('Fall 2025'), 253);
      expect(termCode('261'), 261);
      expect(termCode(null), -1);
      expect(termCode('n/a'), -1);
      expect(stripTermCode('[261] Spring 2026'), 'Spring 2026');
    });

    test('clock', () {
      expect(parseClock('08:30:00'), (8, 30));
      expect(clockMinutes('12:15 am'), 15);
      expect(clockMinutes('24:00'), isNull);
      expect(clockMinutes(null), isNull);
    });

    test('course codes', () {
      expect(normalizeCourseCode(' cse-2217 '), 'CSE2217');
    });

    test('labs are recognised by the whole word', () {
      for (final lab in [
        'Data Structure Laboratory',
        'Electronics Lab',
        'Physics Lab-1',
        'Sessional on Networks',
      ]) {
        expect(isLabCourse(title: lab), isTrue, reason: lab);
      }
      for (final theory in ['Labor Economics', 'Elaborate Design', null]) {
        expect(isLabCourse(title: theory), isFalse, reason: theory);
      }
    });

    test('the admission trimester comes from the student ID', () {
      expect(admissionTerm('0112330123'), 233);
      expect(admissionTerm('011221234'), 221);
      expect(admissionTerm(' 0112520001 '), 252);
      for (final other in [null, '', '12345', '0112390123', '01123301234']) {
        expect(admissionTerm(other), isNull, reason: '$other');
      }
    });
  });
}
