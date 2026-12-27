/// Fixture data, provider overrides and helpers for tests that show real pages
/// without a network.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/domain/grading.dart';
import 'package:open_campus/core/theme/app_theme.dart';
import 'package:open_campus/features/academics/advising_model.dart';
import 'package:open_campus/features/academics/calendar_model.dart';
import 'package:open_campus/features/academics/course_history_model.dart';
import 'package:open_campus/features/academics/exam_routine_model.dart';
import 'package:open_campus/features/academics/exam_slots_model.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/academics/uiu_notices_model.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/dashboard/models.dart';
import 'package:open_campus/features/dashboard/notices_model.dart';
import 'package:open_campus/features/faculty/faculty_model.dart';
import 'package:open_campus/features/courses/course_page.dart';
import 'package:open_campus/features/courses/courses_page.dart';
import 'package:open_campus/features/faculty/faculty_page.dart';
import 'package:open_campus/features/faculty/teacher_page.dart';
import 'package:open_campus/features/home/notices_page.dart';
import 'package:open_campus/features/home/whats_new.dart';
import 'package:open_campus/features/plan/next_term.dart';
import 'package:open_campus/features/plan/next_term_page.dart';
import 'package:open_campus/features/plan/compare_page.dart';
import 'package:open_campus/features/plan/degree_page.dart';
import 'package:open_campus/features/plan/gpa_page.dart';
import 'package:open_campus/features/plan/gpa_state.dart';
import 'package:open_campus/features/plan/majors_page.dart';
import 'package:open_campus/features/plan/retakes_page.dart';
import 'package:open_campus/features/plan/scholarship_page.dart';
import 'package:open_campus/features/plan/shaped_page.dart';
import 'package:open_campus/features/plan/tuition_page.dart';
import 'package:open_campus/features/plan/withdraw_page.dart';
import 'package:open_campus/features/schedule/schedule_state.dart';
import 'package:open_campus/features/sections/planner_page.dart';
import 'package:open_campus/features/sections/planner_state.dart';
import 'package:open_campus/features/shell/shell_state.dart';
import 'package:open_campus/features/finance/bill_model.dart';
import 'package:open_campus/features/onboarding/onboarding_screen.dart';
import 'package:open_campus/features/profile/profile_page.dart';
import 'package:open_campus/features/sections/section_catalog_model.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:open_campus/shared/widgets.dart';

/// A resource controller pinned to fixed data; never touches the network.
class FixedResource<T> extends ResourceController<T> {
  FixedResource(super.ref, T data, {bool cached = false})
      : super(resource: 'fixture', path: '/fixture', parse: (_) => data) {
    state = ResData(Loaded(
        data, cached ? Freshness.cached : Freshness.live, DateTime.now()));
  }

  @override
  Future<void> load({bool force = false}) async {}
}

/// A resource that could not be loaded and has no saved copy. Counts the retries.
class FailedResource<T> extends ResourceController<T> {
  int loads = 0;
  FailedResource(super.ref)
      : super(
            resource: 'fixture',
            path: '/fixture',
            parse: (_) => throw UnimplementedError()) {
    state = ResError<T>('The server is down.');
  }

  @override
  Future<void> load({bool force = false}) async => loads++;
}

class _SignedIn extends AuthController {
  _SignedIn(super.ref) {
    state = const AuthSignedIn('011221000');
  }

  @override
  Future<void> restore() async {}
}

final _home = HomeSummary.fromJson({
  'name': 'Test Student With A Fairly Long Name',
  'roll': '011221000',
  'dob': '1 Jan 2003',
  'blood_group': 'O+',
  'phone': '01700000000',
  'father_name': 'Parent One',
  'mother_name': 'Parent Two',
  'current_term': {'code': '261', 'name': 'Spring 2026'},
  'next_terms': [
    {'code': '262', 'name': 'Summer 2026'}
  ],
  'cgpa': 3.67,
  'completed_credits': 96,
  'current_balance': 12500,
  'total_billed': 650000,
  'total_paid': 620000,
  'total_waived': 17500,
  'advisor': {
    'name': 'Dr. Advisor Name',
    'initial': 'ADN',
    'room': '0421',
    'email': 'advisor@example.edu',
    'phone': '01800000000',
  },
  'routine': [
    for (final day in [
      'Saturday',
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday'
    ]) ...[
      {
        'day': day,
        'course_code': 'CSE 4165 Web Programming Laboratory',
        'section': 'A',
        'start': '08:30 AM',
        'end': '09:50 AM',
      },
      {
        'day': day,
        'course_code': 'CSE 3521',
        'section': 'B',
        'title': 'Database Management Systems',
        'start': '11:11 AM',
        'end': '12:30 PM',
      },
    ],
    {
      'day': 'Saturday',
      'course_code': 'CSE 4000A',
      'section': 'I',
      'title': 'Final Year Design Project - I',
      'start': '01:51 PM',
      'end': '04:20 PM',
    },
  ],
});

final _results = ResultsData.fromJson({
  'latest_cgpa': 3.67,
  'semesters': [
    {'year': 2026, 'semester': 'Spring', 'gpa': 3.80, 'cgpa': 3.67},
    {'year': 2025, 'semester': 'Fall', 'gpa': 3.40, 'cgpa': 3.62},
    {'year': 2025, 'semester': 'Summer', 'gpa': 3.90, 'cgpa': 3.70},
    {'year': 2025, 'semester': 'Spring', 'gpa': 3.55, 'cgpa': 3.60},
  ],
});

final _attendance = AttendanceData.fromJson({
  'courses': [
    {
      'course_code': 'CSE 4165',
      'title': 'Web Programming Laboratory',
      'section': 'A',
      'absent': 2,
      'present': 10,
      'total_held': 12,
    },
    {
      'course_code': 'CSE 3521',
      'title': 'Database Management Systems',
      'section': 'B',
      'absent': 5,
      'present': 7,
      'total_held': 12,
    },
    {
      'course_code': 'EEE 2113',
      'title': 'Electrical Circuits',
      'section': 'C',
      'absent': 0,
      'present': 12,
      'total_held': 12,
    },
  ],
});

final _notices = NoticesData.fromJson({
  'notices': [
    {
      'notice_id': '1',
      'title': 'Registration for Summer 2026 opens next week for all programs',
      'posted_by': 'Registrar',
      'posted_date': '20 Oct 2026',
    },
    {
      'notice_id': '2',
      'title': 'Library closed on Friday',
      'posted_by': 'Library',
      'posted_date': '19 Oct 2026',
    },
  ],
});

/// A trimester with a retake at half price, a final project without a waiver and
/// half of the other tuition waived: 36,888 in all, of which 10,000 is paid.
BillData billFixture({
  String trimester = '2026 Spring',
  String billed = 'Feb-26',
  String paid = '01-Mar-26',
}) =>
    BillData.fromJson({
      'total_billed': 650000,
      'total_discount': 17500,
      'total_paid': 620000,
      'balance': 26887.5,
      'payment_methods': [
        {'code': 'bk', 'name': 'bKash'},
        {'code': 'vm', 'name': 'Visa / Master'},
      ],
      'items': [
        {'fee_type': 'Student Payment', 'payment': 10000, 'date': paid},
        {
          'fee_type': 'Tuition Waiver',
          'discount': -11050,
          'trimester': trimester,
          'date': '26-$billed',
        },
        {
          'fee_type': 'Retake Discount',
          'discount': -8287.5,
          'trimester': trimester,
          'date': '25-$billed',
          'remark': '50% Discount for 1st time Retake',
        },
        {
          'fee_type': 'Trimester Fee/ Semester Fee',
          'amount': 6500,
          'trimester': trimester,
          'date': '25-$billed',
        },
        for (final (code, credit) in const [
          ('CSE 4165', 1),
          ('CSE 3521', 3),
          ('CSE 4000A', 2),
          ('MATH 2205', 3),
        ])
          {
            'fee_type': 'Tuition Fee',
            'course_code': code,
            'credit': credit,
            'amount': credit * 5525,
            'trimester': trimester,
            'date': '25-$billed',
          },
        {
          'fee_type': 'Tuition Fee',
          'course_code': 'EEE 2113',
          'credit': 3,
          'amount': 16575,
          'trimester': '2025 Fall',
          'date': '20-Oct-25',
        },
        {'fee_type': 'Student Payment', 'payment': 16575, 'date': '25-Oct-25'},
      ],
    });

/// The graded courses add up to the CGPA, as on UCAM.
final _history = CourseHistoryData.fromJson({
  'program': 'B.Sc. in Computer Science & Engineering',
  'batch': '221',
  'cgpa': 3.67,
  'degree_requirement': 137,
  'completed_credits': 96,
  'attempted_credits': 99,
  'waived_credits': 0,
  'trimester_gpas': [
    {'trimester': '253', 'credit': 12, 'gpa': 3.40, 'cgpa': 3.62},
    {'trimester': '261', 'credit': 12, 'gpa': 3.80, 'cgpa': 3.67},
  ],
  'courses': [
    for (final (code, name, credit) in const [
      ('CSE 4165', 'Web Programming Laboratory', 1),
      ('CSE 3521', 'Database Management Systems', 3),
      ('CSE 4000A', 'Final Year Design Project - I', 2),
      ('MATH 2205', 'Probability and Statistics', 3),
    ])
      {
        'trimester': '261',
        'course_code': code,
        'course_name': name,
        'credit': credit,
        'is_running': true,
      },
    for (final (code, name, credit, grade, point) in const [
      ('EEE 2113', 'Electrical Circuits', 3, 'B+', 3.33),
      ('MATH 2205', 'Probability and Statistics', 3, 'F', 0),
      ('PHY 2105', 'Physics', 3, 'C-', 1.67),
      ('ENG 1013', 'Intensive English II', 3, 'B-', 2.67),
      ('CSE 1111', 'Structured Programming Language', 3, 'A', 4),
    ])
      {
        'trimester': '253',
        'course_code': code,
        'course_name': name,
        'credit': credit,
        'grade': grade,
        'point': point,
      },
  ],
});

/// Six trimesters with labs, a project, retakes and a withdrawal. The running
/// courses are those of the pictures.
final longHistory = () {
  const past = <(String, List<(String, String, double, String)>)>[
    (
      '243',
      [
        ('ENG 1011', 'English I', 3, 'B+'),
        ('MATH 1151', 'Fundamental Calculus', 3, 'D'),
        ('CSE 1110', 'Introduction to Computer Systems', 1, 'A'),
        ('PHY 2105', 'Physics', 3, 'C-'),
      ]
    ),
    (
      '251',
      [
        ('CSE 1111', 'Structured Programming Language', 3, 'B'),
        ('CSE 1112', 'Structured Programming Language Laboratory', 1, 'A'),
        ('MATH 1151', 'Fundamental Calculus', 3, 'B+'),
        ('ENG 1013', 'English II', 3, 'A-'),
        ('CSE 2213', 'Discrete Mathematics', 3, 'C+'),
      ]
    ),
    (
      '252',
      [
        ('CSE 2215', 'Data Structure and Algorithms I', 3, 'A-'),
        ('CSE 2216', 'Data Structure and Algorithms I Laboratory', 1, 'A'),
        ('MATH 2183', 'Calculus and Linear Algebra', 3, 'F'),
      ]
    ),
    (
      '253',
      [
        ('MATH 2183', 'Calculus and Linear Algebra', 3, 'C'),
        ('CSE 1325', 'Digital Logic Design', 3, 'B+'),
        ('CSE 1326', 'Digital Logic Design Laboratory', 1, 'A-'),
        ('SOC 2101', 'Society, Environment and Engineering Ethics', 3, 'A'),
      ]
    ),
    (
      '261',
      [
        ('CSE 1115', 'Object Oriented Programming', 3, 'A'),
        ('CSE 1116', 'Object Oriented Programming Laboratory', 1, 'A'),
        ('CSE 2217', 'Data Structure and Algorithms II', 3, 'B'),
        ('CSE 3313', 'Computer Architecture', 3, 'B-'),
        ('ECO 4101', 'Economics', 3, 'W'),
      ]
    ),
    (
      '262',
      [
        ('CSE 3521', 'Database Management Systems', 3, 'A-'),
        ('CSE 3522', 'Database Management Systems Laboratory', 1, 'A'),
        ('BDS 1201', 'History of the Emergence of Bangladesh', 2, 'A'),
      ]
    ),
  ];
  final point = {for (final g in uiuGrades) g.letter: g.point};
  final latest = <String, (double, double)>{};
  final terms = <Map<String, Object?>>[];
  final courses = <Map<String, Object?>>[];
  double average(Iterable<(double, double)> of) =>
      of.fold(0.0, (s, c) => s + c.$1 * c.$2) /
      of.fold(0.0, (s, c) => s + c.$1);
  double round(double v) => (v * 100).round() / 100;
  for (final (term, taken) in past) {
    final graded = [
      for (final (code, _, credit, grade) in taken)
        if (grade != 'W') (code, credit, point[grade]!),
    ];
    for (final (code, credit, p) in graded) {
      latest[code] = (credit, p);
    }
    terms.add({
      'trimester': term,
      'credit': graded.fold<double>(0, (s, c) => s + c.$2),
      'gpa': round(average([for (final (_, c, p) in graded) (c, p)])),
      'cgpa': round(average(latest.values)),
    });
    for (final (code, name, credit, grade) in taken) {
      courses.add({
        'trimester': term,
        'course_code': code,
        'course_name': name,
        'credit': credit,
        'grade': grade,
        'point': grade == 'W' ? 0 : point[grade],
      });
    }
  }
  return CourseHistoryData.fromJson({
    'program': 'B.Sc. in Computer Science & Engineering',
    'batch': '243',
    'cgpa': terms.last['cgpa'],
    'degree_requirement': 138,
    'completed_credits': latest.values.fold(0.0, (s, c) => s + c.$1),
    'trimester_gpas': terms,
    'courses': [
      for (final (code, name, credit) in const [
        ('CSE 3421', 'Software Engineering', 3),
        ('CSE 3411', 'System Analysis and Design', 3),
        ('EEE 2113', 'Electrical Circuits', 3),
        ('CSE 3422', 'Software Engineering Laboratory', 1),
        ('CSE 4000A', 'Final Year Design Project - I', 2),
      ])
        {
          'trimester': '263',
          'course_code': code,
          'course_name': name,
          'credit': credit,
          'is_running': true,
        },
      ...courses,
    ],
  });
}();

AcademicCalendarData calendarFixture(
    {String term = 'Spring 2026', DateTime? today}) {
  final now = today ?? DateTime.now();
  String d(int days) {
    final t = now.add(Duration(days: days));
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  return AcademicCalendarData.fromJson({
    'calendars': [
      {
        'title': 'Academic Calendar $term',
        'term': term,
        'program': 'Undergraduate',
        'revised': false,
        'events': [
          {
            'event': 'Classes begin',
            'day': 'Sat',
            'start_date': d(-30),
            'date_text': 'Earlier',
          },
          {
            'event': '1st installment payment deadline',
            'day': 'Sun',
            'start_date': d(5),
            'date_text': 'In five days',
          },
          for (final (n, days) in [('2nd', 35), ('3rd', 64)])
            {
              'event': '$n installment payment deadline',
              'day': 'Sun',
              'start_date': d(days),
              'date_text': 'Later',
            },
          {
            'event': 'Mid-term examinations',
            'day': 'Sat-Thu',
            'start_date': d(12),
            'end_date': d(18),
            'date_text': 'Mid term week',
          },
          {
            'event': 'Last Day of Course Withdrawal',
            'day': 'Wed',
            'start_date': d(36),
            'date_text': 'After the mid-term',
          },
          {
            'event': 'Eid Holiday',
            'day': 'Mon',
            'start_date': d(40),
            'date_text': 'Holiday',
          },
        ],
      },
    ],
  });
}

final _catalog = SectionCatalogData.fromJson({
  'trimester': 'Spring 2026',
  'courses': [
    for (final (i, (code, name)) in const [
      ('CSE 3421', 'Software Engineering'),
      ('CSE 4165', 'Web Programming Laboratory'),
      ('EEE 2113', 'Electrical Circuits'),
      ('MATH 2205', 'Probability and Statistics'),
    ].indexed)
      {
        'formal_code': code,
        'name': name,
        'credits': 3,
        'sections': [
          for (final (section, days) in const [
            ('A', ['Saturday', 'Tuesday']),
            ('B', ['Sunday', 'Wednesday']),
          ])
            {
              'section': section,
              'faculty_name': 'Dr. Example Faculty Member',
              'faculty_code': 'EFM',
              'room': '0421',
              'capacity': 40,
              'schedule': [
                for (final day in days)
                  {
                    'day': day,
                    'start': '${(8 + i * 2).toString().padLeft(2, '0')}:30',
                    'end': '${(9 + i * 2).toString().padLeft(2, '0')}:50',
                  },
              ],
            },
        ],
      },
  ],
});

final _advising = AdvisingData.fromJson({
  'offered': [
    for (final c in _catalog.courses)
      {
        'code': c.formalCode,
        'title': c.name,
        'credit': 3,
        'group': 'Core',
        'mandatory': true,
      },
  ],
  'taken': [
    {'code': 'CSE 3421', 'title': 'Software Engineering', 'credit': 3},
  ],
});

/// Of the next trimester, and one that still is of the last.
final examSlotsFixture = ExamSlotsData.fromJson({
  'sheets': [
    {
      'label': 'Exam Routine BSCSE & BSDS Summer 2026',
      'url': 'https://example.edu/routine',
      'trimester': 'Summer 2026',
      'read_at': '2026-05-20T08:00:00+00:00',
      'times': [
        {'start': 540, 'end': 660},
        {'start': 705, 'end': 825},
        {'start': 870, 'end': 990},
      ],
      'courses': [
        for (final (code, day, slot, onlyFinal) in const [
          ('CSE 3421', 5, 3, false),
          ('EEE 2113', 5, 3, false),
          ('PHY 2105', 5, 1, true),
          ('MATH 2205', 2, 3, false),
        ])
          {
            'code': code,
            'slots': [
              {'day': day, 'slot': slot}
            ],
            'only_final': onlyFinal,
          },
      ],
    },
    {
      'label': 'Exam Routine BA in English Spring 2026',
      'url': 'https://example.edu/english',
      'trimester': 'Spring 2026',
      'courses': [
        {
          'code': 'ENG 1013',
          'slots': [
            {'day': 1, 'slot': 2}
          ],
        },
      ],
    },
  ],
});

final _details = detailsFixture();

CourseDetails detailsFixture({int held = 24, int absent = 3}) {
  final missed = {for (var i = 0; i < absent; i++) (3 + i * 7) % held};
  return CourseDetails.fromJson({
    'rank': 7,
    'students': 38,
    'average': 33.25,
    'highest': 47,
    'classes': [
      for (var i = 0; i < held; i++)
        {
          'date': '2026-${i < 12 ? '11' : '10'}-'
              '${(28 - i % 12 * 2).toString().padLeft(2, '0')}',
          'status': missed.contains(i) ? 'absent' : 'present',
          'punched_at': missed.contains(i) ? null : '08:3${i % 10} AM',
        },
    ],
    'schedule': [
      for (final day in ['Saturday', 'Tuesday'])
        {'day': day, 'time': '08:30 AM - 09:50 AM', 'room': '0421'},
    ],
    'teacher': {
      'name': 'Dr. Example Faculty Member',
      'initials': 'EFM',
      'designation': 'Associate Professor',
      'email': 'example.faculty@example.edu',
      'room': '919 (B)',
      'counselling': [
        {
          'day': 'Sunday',
          'times': ['09:50 AM - 11:10 AM', '03:10 PM - 04:30 PM'],
          'room': '919 (B)',
        },
        {
          'day': 'Wednesday',
          'times': ['11:10 AM - 12:30 PM'],
          'room': '919 (B)'
        },
      ],
    },
  });
}

/// Rooms and teachers of the running courses.
final _classTimes = [
  for (final (course, room, initials) in const [
    ('CSE 4165', '328', 'EFM'),
    ('CSE 3521', '404', 'EFM'),
    ('CSE 4000A', '711', 'ADN'),
  ])
    CourseTimes.fromJson({
      'course': course,
      'initials': initials,
      'schedule': [
        {'day': 'Saturday', 'time': '08:30 AM - 09:50 AM', 'room': room},
      ],
    }),
];

/// Every data provider pinned to the fixtures above.
List<Override> testOverrides() => [
      authControllerProvider.overrideWith((ref) => _SignedIn(ref)),
      homeProvider
          .overrideWith((ref) => FixedResource(ref, _home, cached: true)),
      resultsProvider.overrideWith((ref) => FixedResource(ref, _results)),
      attendanceProvider.overrideWith((ref) => FixedResource(ref, _attendance)),
      noticesProvider.overrideWith((ref) => FixedResource(ref, _notices)),
      billProvider.overrideWith((ref) => FixedResource(ref, billFixture())),
      courseHistoryProvider.overrideWith((ref) => FixedResource(ref, _history)),
      academicCalendarProvider
          .overrideWith((ref) => FixedResource(ref, calendarFixture())),
      sectionCatalogProvider
          .overrideWith((ref) => FixedResource(ref, _catalog)),
      classTimesProvider.overrideWith((ref) async => _classTimes),
      advisingProvider.overrideWith((ref) => FixedResource(ref, _advising)),
      avatarProvider.overrideWith((ref) async => null),
      examRoutineProvider.overrideWith((ref) async => ExamRoutineData.fromJson({
            'routines': [
              {
                'label': 'BSCSE Mid Spring 2026',
                'url': 'https://example.edu/routine',
              },
            ],
          })),
      examSlotsProvider.overrideWith((ref) async => examSlotsFixture),
      uiuNoticesProvider
          .overrideWith((ref, page) async => UiuNoticesData.fromJson({
                'page': page,
                'total_pages': 12,
                'notices': [
                  for (var i = 0; i < 10; i++)
                    {
                      'title': 'Notice $i about registration for all of the '
                          'undergraduate programs',
                      'url': 'https://example.edu/$i',
                      'date_text': '20 Oct 2026',
                    },
                ],
              })),
      marksOverviewProvider.overrideWith((ref) async => const MarksOverview(
            selected: '261',
            trimesters: [
              TrimesterOption(value: '261', label: '[261] Spring 2026'),
              TrimesterOption(value: '253', label: '[253] Fall 2025'),
            ],
          )),
      markCoursesProvider.overrideWith((ref, trimester) async => [
            for (final c in _catalog.courses)
              TrimesterOption(
                  value: c.formalCode, label: '${c.formalCode} ${c.name} [A]'),
          ]),
      markCourseProvider.overrideWith((ref, key) async => CourseMarks.fromJson({
            'course': key.course,
            'trimester': '261',
            'total_class': 24,
            'present': 20,
            'total_obtained': 41.5,
            'total_max': 50,
            'components': [
              {
                'name': 'Class Tests',
                'obtained': 16.5,
                'max': 20,
                'rule': 'Best 3 (Three)',
                'tests': [
                  {'name': 'Class Tests 1', 'obtained': 18, 'max': 20},
                  {'name': 'Class Tests 2', 'obtained': 15, 'max': 20},
                  {'name': 'Class Tests 3', 'max': 20, 'absent': true},
                ],
              },
              {'name': 'Mid Term', 'obtained': 25, 'max': 30},
              {'name': 'Final'},
            ],
          })),
      courseDetailsProvider.overrideWith((ref, key) async => _details),
      facultyProvider.overrideWith((ref) => FixedResource(ref, _faculty)),
      facultyWeekProvider.overrideWith((ref, id) async => _facultyWeek),
    ];

final _faculty = FacultyData.fromJson({
  'trimester': 'Fall 2026',
  'teachers': [
    {
      'id': '1',
      'name': 'Dr. A Teacher With A Fairly Long Name Indeed',
      'initials': 'ATWFL',
    },
    {'id': '2', 'name': 'B Teacher'},
    for (var i = 3; i < 360; i++)
      {'id': '$i', 'name': 'Teacher Number $i', 'initials': 'TN$i'},
  ],
});

final _facultyWeek = FacultyWeek.fromJson({
  'slots': [
    for (final (kind, title, room) in [
      ('class', 'CSE 4165 (A)', '0524'),
      ('counselling', null, '919 (B)'),
      ('office', 'Departmental Meeting', null),
    ])
      for (final day in ['Saturday', 'Sunday', 'Tuesday', 'Wednesday'])
        {
          'day': day,
          'time': '08:30 AM - 09:50 AM',
          'kind': kind,
          'title': title,
          'room': room,
        },
  ],
});

/// The app opened at [tab], after [prepare] and with [page] on top.
class InShell extends ConsumerStatefulWidget {
  final ShellTab tab;
  final void Function(WidgetRef ref)? prepare;
  final Widget? page;
  const InShell(this.tab, {super.key, this.prepare, this.page});

  @override
  ConsumerState<InShell> createState() => _InShellState();
}

class _InShellState extends ConsumerState<InShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shell = ref.read(shellProvider.notifier)..open(widget.tab);
      widget.prepare?.call(ref);
      final page = widget.page;
      if (page == null) return;
      // Once the tab is there to put it on.
      WidgetsBinding.instance.addPostFrameCallback((_) => shell.push(page));
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  @override
  Widget build(BuildContext context) => const AppShell();
}

void _meetTeacher(WidgetRef ref) =>
    ref.read(scheduleTeacherProvider.notifier).state =
        ScheduleTeacher.ofCourse(_details.teacher!);

void _planWeek(WidgetRef ref) {
  final planner = ref.read(plannerProvider.notifier);
  for (final c in _catalog.courses.skip(1)) {
    planner.toggleCourse(c);
  }
  planner.suggest(const PlannerWishes());
}

/// Courses whose exams are on one day, two of them at the same time.
void _pickCourses(WidgetRef ref) {
  for (final code in const ['EEE2113', 'PHY2105', 'ENG1013']) {
    ref.togglePicked(ref.read(nextTermProvider).courses[code]!);
  }
}

void showCgpa(WidgetRef ref) =>
    ref.read(revealedSecretsProvider.notifier).state = {Secrets.cgpa};

/// The CGPA shown, two courses taken again and a third plan.
void pickRetakes(WidgetRef ref) {
  showCgpa(ref);
  ref.read(pickedRetakesProvider.notifier).state = {
    for (final o in ref.read(retakeOptionsProvider).take(2)) o.key: o.realistic,
  };
}

/// As if this had changed since the last visit.
void _changes(WidgetRef ref) {
  final news = ref.read(newsProvider.notifier);
  for (final changes in const [
    <News>[],
    [
      News(NewsKind.absence, '1 new absence in Database Management Systems',
          detail: 'You missed 5 of 12 classes', course: 'CSE 3521'),
      News(NewsKind.result, 'Your result of Fall 2025 is out',
          detail: 'Under Courses, All terms'),
      News(NewsKind.classes, 'New class times for Electrical Circuits',
          detail: 'Sat 08:30 AM, Tue 08:30 AM', course: 'EEE 2113'),
      News(NewsKind.money, 'Your payment of ৳ 10,000 arrived',
          detail: '৳ 12,500 open on your bill'),
      News(NewsKind.notice, '2 new notices',
          detail: 'Registration for Summer 2026 opens next week · Library '
              'closed on Friday'),
      News(NewsKind.notice, 'Exam routine published', detail: 'New notice'),
    ],
  ]) {
    news.saw<List<News>>(changes, (_, now) => now);
  }
}

/// Every screen of the app, by a short name.
final pages = <String, Widget Function()>{
  'home': () => const AppShell(),
  'home with news': () => const InShell(ShellTab.home, prepare: _changes),
  'week': () => const InShell(ShellTab.schedule),
  'week with a teacher': () =>
      const InShell(ShellTab.schedule, prepare: _meetTeacher),
  'dates': () => InShell(ShellTab.schedule,
      prepare: (ref) =>
          ref.read(scheduleViewProvider.notifier).state = ScheduleView.dates),
  'exams': () => InShell(ShellTab.schedule,
      prepare: (ref) =>
          ref.read(scheduleViewProvider.notifier).state = ScheduleView.exams),
  'faculty': () => const InShell(ShellTab.schedule, page: FacultyPage()),
  'teacher': () =>
      InShell(ShellTab.schedule, page: TeacherPage(_faculty.teachers.first)),
  'courses': () => const InShell(ShellTab.courses),
  'course': () =>
      const InShell(ShellTab.courses, page: CoursePage(code: 'CSE 3421')),
  'all terms': () => InShell(ShellTab.courses,
      prepare: (ref) =>
          ref.read(coursesTabProvider.notifier).state = CoursesTab.all),
  'finance': () => const InShell(ShellTab.finance),
  'plan': () => const InShell(ShellTab.plan),
  'planner': () => const InShell(ShellTab.plan, page: PlannerPage()),
  'planned week': () =>
      const InShell(ShellTab.plan, prepare: _planWeek, page: PlannerPage()),
  'gpa': () => const InShell(ShellTab.plan, page: GpaPage()),
  'gpa shown': () =>
      const InShell(ShellTab.plan, prepare: showCgpa, page: GpaPage()),
  'retakes': () =>
      const InShell(ShellTab.plan, prepare: pickRetakes, page: RetakesPage()),
  'compare': () => InShell(ShellTab.plan, prepare: (ref) {
        pickRetakes(ref);
        ref.addPlan();
      }, page: const ComparePage()),
  'shaped': () =>
      const InShell(ShellTab.plan, prepare: showCgpa, page: ShapedPage()),
  'scholarship': () => const InShell(ShellTab.plan, page: ScholarshipPage()),
  'withdraw': () => InShell(ShellTab.courses,
      prepare: showCgpa,
      page: Consumer(
          builder: (_, ref, __) => WithdrawPage(
              code: ref
                  .watch(courseHistoryProvider)
                  .dataOrNull!
                  .courses
                  .firstWhere((c) => c.isRunning)
                  .courseCode!))),
  'tuition': () => const InShell(ShellTab.plan, page: TuitionPage()),
  'until graduation': () =>
      const InShell(ShellTab.plan, page: TuitionPage(untilGraduation: true)),
  'degree': () => const InShell(ShellTab.plan, page: DegreePage()),
  'majors': () => const InShell(ShellTab.plan, page: MajorsPage()),
  'next term': () =>
      const InShell(ShellTab.plan, prepare: _pickCourses, page: NextTermPage()),
  'notices': () => const InShell(ShellTab.home, page: NoticesPage()),
  'profile': () => const InShell(ShellTab.home, page: ProfilePage()),
  'login': () => const LoginScreen(),
  'onboarding': () => OnboardingScreen(onDone: () {}),
};

/// Shows [page] with the fixtures and lets its entrance finish, or runs it
/// for [steps] tenths of a second.
Future<void> pumpPage(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool dark = false,
  List<Override> overrides = const [],
  int steps = 20,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [...testOverrides(), ...overrides],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: page,
    ),
  ));
  await settle(tester, steps);
}

/// Pages animate forever, so [WidgetTester.pumpAndSettle] can't be used. Many
/// small steps, because an animation only starts on the frame after its cause.
Future<void> settle(WidgetTester tester, [int steps = 20]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Loads the app's own fonts; the default test font is far wider and would
/// report overflows no user can see.
Future<void> loadAppFonts() async {
  Future<void> load(String family, List<String> files) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    return loader.load();
  }

  await load('Google Sans Flex', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
      'GoogleSansFlex-$w',
  ]);
  await load('Open Campus Symbols', ['OpenCampusSymbols']);

  // Material icons ship with the Flutter SDK.
  final icons = File('${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')
          ..addFont(
              Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
        .load();
  }
}
