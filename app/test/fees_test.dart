import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/fees.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/finance/payment_plan.dart';
import 'package:open_campus/features/plan/transcript.dart';

HistoryCourse _course(String code, String term, double credit, double point) =>
    HistoryCourse(
        courseCode: code, trimester: term, credit: credit, point: point);

void main() {
  group('installments', () {
    /// With a trimester fee of 6,000.
    List<Installment> plan(double balance, double tuition,
            {double registration = 0, double other = 0}) =>
        installmentsFor(FeeEstimate(tuition, 6000, 0, 0),
            balance: balance, registration: registration, other: other);
    List<double> left(double balance, double tuition,
            {double registration = 0}) =>
        [
          for (final i in plan(balance, tuition, registration: registration))
            i.left
        ];

    test('are 40 and 70 percent of the tuition, then all', () {
      expect(left(56000, 50000), [20000, 35000, 56000]);
    });

    test('need no share of the trimester fee before the last date', () {
      // 43,000 was paid, which is 70% of the tuition but not of all fees.
      final i =
          installmentsFor(const FeeEstimate(60000, 6500, 0, 0), balance: 23500);
      expect([for (final x in i) x.minimum], [24000, 42000, 66500]);
      expect([for (final x in i) x.left], [0, 0, 23500]);
    });

    test('are of the tuition after waivers and discounts', () {
      final i = installmentsFor(const FeeEstimate(50000, 6000, 5000, 15000),
          balance: 36000);
      expect([for (final x in i) x.minimum], [12000, 21000, 36000]);
    });

    test('count what was paid and what is still open from before', () {
      expect(left(31000, 50000), [0, 10000, 31000]);
      expect(left(59000, 50000), [23000, 38000, 59000]);
      expect(left(-4000, 50000), [0, 0, 0]);
    });

    test('have other fees on top at once', () {
      final i = plan(56500, 50000, other: 500);
      expect([for (final x in i) x.minimum], [20500, 35500, 56500]);
      expect([for (final x in i) x.left], [20500, 35500, 56500]);
    });

    test('are of the rest of all fees after a payment at registration', () {
      expect(left(65000, 59000, registration: 20000),
          [20000, 38000, 51500, 65000]);
      expect(left(45000, 59000, registration: 20000), [0, 18000, 31500, 45000]);
      expect(left(12000, 6000, registration: 20000), [12000],
          reason: 'nothing after it');
    });

    test('are in whole taka', () {
      expect(left(6100.5, 100.5), [41, 71, 6101]);
    });

    test('only add what the dates before did not take', () {
      expect([for (final i in plan(31000, 50000)) i.part], [0, 10000, 21000]);
    });

    test('at registration only from 252 on', () {
      expect(registrationPayment('0112330123'), 0);
      expect(registrationPayment('0112520001'), 20000);
      expect(registrationPayment(null), 0);
    });
  });

  test('a waiver covers neither retakes nor the project nor the fee', () {
    final e = FeeEstimate.of(const [
      FeeCourse(6),
      FeeCourse(3, firstRetake: true, waivable: false),
      FeeCourse(3, waivable: false), // a second retake
      FeeCourse(2, waivable: false), // the project
    ], perCredit: 1000, trimesterFee: 6500, waiver: 0.5);
    expect((e.tuition, e.retakeDiscount, e.waived), (14000, 1500, 3000));
    expect(e.total, 16000);
  });

  test('project courses are told from courses about projects', () {
    for (final title in [
      'Final Year Design Project - I',
      'Project / Thesis',
      'Internship',
      'Thesis (Part 2)',
    ]) {
      expect(isProjectCourse(title), isTrue, reason: title);
    }
    for (final title in [
      'Project Management',
      'Software Project Lab',
      'Hypothesis Testing',
      null
    ]) {
      expect(isProjectCourse(title), isFalse, reason: title);
    }
  });

  test('the fees of a trimester are read from its bill', () {
    final bill = BillData.fromJson({
      'items': [
        {'fee_type': 'Late Fee', 'amount': 500, 'trimester': '2026 Fall'},
        {
          'fee_type': 'Trimester Fee/ Semester Fee',
          'amount': 6500,
          'trimester': '2026 Fall'
        },
        for (final credit in [3, 3, 1])
          {
            'fee_type': 'Tuition Fee',
            'course_code': 'CSE 100$credit',
            'credit': credit,
            'amount': credit * 6000,
            'trimester': '2026 Fall',
          },
        {'fee_type': 'Admission Fee', 'amount': 9000, 'trimester': '2026 Fall'},
        {'fee_type': 'Student Payment', 'payment': 9000},
        {
          'fee_type': 'Tuition Fee',
          'course_code': 'CSE 1',
          'credit': 3,
          'amount': 15000,
          'trimester': '2026 Summer'
        },
      ],
    });
    expect(bill.fees.map((f) => f.term), ['2026 Fall', '2026 Summer']);
    final f = bill.latestFees!;
    expect((f.credits, f.perCredit, f.trimesterFee, f.other),
        (7, 6000, 6500, 9500));
    expect(f.total, 48500, reason: 'fines and one-off fees are due at once');
    expect(BillData().latestFees, isNull);
  });

  BillData bill(List<Map<String, Object?>> items, [double? balance]) =>
      BillData.fromJson({'items': items, 'balance': balance});
  Map<String, Object?> tuition(String term, double credit, double amount) => {
        'fee_type': 'Tuition Fee',
        'course_code': 'CSE $credit',
        'credit': credit,
        'amount': amount,
        'trimester': term,
        'date': term == '2026 Fall' ? '25-Oct-26' : '25-Jun-26',
      };

  test('what is open is of the newest trimester, whenever it was paid', () {
    final items = [
      {'fee_type': 'Payment', 'payment': 20000, 'date': '26-Oct-26'},
      tuition('2026 Fall', 3, 20000),
      {'fee_type': 'Payment', 'payment': 5000, 'date': '26-Jun-26'},
      tuition('2026 Summer', 3, 20000),
    ];
    // The second payment also covers the 15,000 left from summer.
    expect(bill(items, 15000).openByTrimester,
        {'2026 Fall': 15000, '2026 Summer': 0});
    expect(bill(items, 25000).openByTrimester,
        {'2026 Fall': 20000, '2026 Summer': 5000});
    expect(bill(items).openByTrimester, {'2026 Fall': 15000, '2026 Summer': 0});
    expect(bill(items, -3000).openByTrimester.values, [0, 0]);
  });

  test('corrections on a bill take back what they correct', () {
    final f = bill([
      tuition('2026 Fall', 3, 18000),
      tuition('2026 Fall', 1, 6000),
      tuition('2026 Fall', 1, -6000),
      {'fee_type': 'Waiver', 'discount': -9000, 'trimester': '2026 Fall'},
      {'fee_type': 'Waiver', 'discount': 4500, 'trimester': '2026 Fall'},
    ]).latestFees!;
    expect(
        (f.credits, f.perCredit, f.tuition, f.waived), (3, 6000, 18000, 4500));
    expect(f.courses.keys, ['CSE 3.0']);
  });

  test('a waived trimester counts, but the price comes from one that has it',
      () {
    final b = bill([
      {'fee_type': 'Trimester Fee', 'amount': 6500, 'trimester': '2026 Fall'},
      {'fee_type': 'Waiver', 'discount': -6500, 'trimester': '2026 Fall'},
      tuition('2026 Summer', 3, 15000),
    ]);
    expect((b.latestFees!.term, b.latestFees!.total), ('2026 Fall', 0));
    expect(
        (b.pricedFees!.term, b.pricedFees!.perCredit), ('2026 Summer', 5000));
  });

  group('the CGPA', () {
    final courses = [
      _course('CSE 1', '251', 3, 4),
      _course('CSE 2', '251', 3, 1),
      _course('CSE 2', '252', 3, 3), // retaken
      _course('CSE 3', '252', 3, 0), // failed
    ];
    Transcript of(double cgpa) => Transcript(CourseHistoryData(
        courses: courses,
        cgpa: cgpa,
        completedCredits: 6,
        degreeRequirement: 12));

    test('counts the latest attempt of each course', () {
      final t = of(2.33);
      expect(t.cgpaWith(const []), closeTo(7 / 3, 1e-9));
      expect((t.attempts('CSE2'), t.attempts('CSE9')), (2, 0));
      expect(t.cgpaWith([(code: 'cse3', credits: 3, point: 4)]),
          closeTo(11 / 3, 1e-9));
      expect(t.cgpaWith([(code: 'CSE 4', credits: 3, point: 4)]),
          closeTo(33 / 12, 1e-9));
    });

    test('leads to a goal over the credits left', () {
      final (:needed, :best) = of(2.33).towards(3.75)!;
      // 21 points so far; the failed course is among the 6 credits left.
      expect(needed, closeTo((3.75 * 12 - 21) / 6, 1e-9));
      expect(best, closeTo(45 / 12, 1e-9));
    });

    test('starts from what UCAM says when the courses don’t add up to it', () {
      final t = of(3.9);
      expect(t.cgpaWith(const []), closeTo(3.9, 1e-9));
      // UCAM's CGPA has the failed course in it, the completed credits don't.
      expect(t.cgpaWith([(code: 'CSE 4', credits: 6, point: 4)]),
          closeTo((3.9 * 9 + 24) / 15, 1e-9));
      expect(t.cgpaWith([(code: 'CSE 3', credits: 3, point: 4)]),
          closeTo((3.9 * 9 + 12) / 9, 1e-9));
      expect(t.towards(3.9)!.needed, closeTo((3.9 * 12 - 3.9 * 9) / 6, 1e-9));
    });

    test('leaves out courses without a grade that counts', () {
      const dropped = HistoryCourse(
          courseCode: 'CSE 1',
          trimester: '252',
          credit: 3,
          grade: 'W',
          point: 0);
      final t = Transcript(CourseHistoryData(
          courses: [_course('CSE 1', '251', 3, 4), dropped], cgpa: 4));
      expect(t.cgpaWith(const []), 4);
    });

    test('counts a withdrawn course for its price, not for the CGPA', () {
      HistoryCourse withdrawn(String term) => HistoryCourse(
          courseCode: 'CSE 9',
          trimester: term,
          credit: 3,
          grade: 'W',
          point: 0);
      Transcript of(List<HistoryCourse> more) => Transcript(CourseHistoryData(
          courses: [_course('CSE 1', '251', 3, 4), ...more], cgpa: 4));

      final once = of([withdrawn('252')]);
      expect(once.attempts('CSE9'), 1, reason: 'the next time is half price');
      expect(once.attempts('CSE9', before: 252), 0);
      expect(once.cgpaWith(const []), 4);
      expect(once.counted.map((c) => c.courseCode), ['CSE 1']);
      expect(once.isOfNow('CSE9'), isFalse);

      final twice = of([withdrawn('252'), _course('CSE 9', '253', 3, 4)]);
      expect(twice.attempts('CSE9'), 2, reason: 'then full price again');
    });

    test('of a transfer student starts with the first grade', () {
      final t = Transcript(const CourseHistoryData(
          cgpa: 0, completedCredits: 30, degreeRequirement: 137));
      expect(t.cgpaWith(const []), isNull);
      expect(t.cgpaWith([(code: 'CSE 1', credits: 3, point: 3)]), 3);
    });

    test('tells the courses of now from the next ones', () {
      final t = Transcript(CourseHistoryData(courses: [
        ...courses,
        const HistoryCourse(
            courseCode: 'CSE 5', trimester: '252', isRunning: true),
      ]));
      expect([
        for (final c in ['CSE1', 'CSE2', 'CSE3', 'CSE5']) t.isOfNow(c)
      ], [
        false,
        true,
        false,
        true
      ]);
      expect((t.attempts('CSE2'), t.attempts('CSE2', before: 252)), (2, 1));
    });

    test('is unknown to a new student', () {
      final t = Transcript(const CourseHistoryData());
      expect(t.cgpaWith(const []), isNull);
      expect(t.cgpaWith([(code: 'CSE 1', credits: 3, point: 3)]), 3);
      expect(t.creditsLeft, isNull);
    });
  });
}
