// Visual-capture harness for manual review: renders the real pages with the
// fixture data and the app's fonts, then writes PNGs to the directory in
// OC_CAPTURE_DIR. A tool, not a test: the name keeps it out of `flutter test`.
//
//   OC_CAPTURE_DIR=C:\shots flutter test test/visual_capture.dart
//
// OC_CAPTURE_SCALE=2 doubles the resolution, as for the README's pictures.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/academics/advising_model.dart';
import 'package:open_campus/features/academics/exam_slots_model.dart';
import 'package:open_campus/features/academics/marks_model.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/dashboard/home_model.dart';
import 'package:open_campus/features/dashboard/models.dart';
import 'package:open_campus/features/faculty/faculty_model.dart';
import 'package:open_campus/shared/now.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

void main() {
  final dir = Platform.environment['OC_CAPTURE_DIR'];
  if (dir == null) return;

  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> shot(WidgetTester tester, String name, Widget page, Size size,
      {bool dark = false, String? tap}) async {
    final key = GlobalKey();
    await pumpPage(tester, RepaintBoundary(key: key, child: page),
        size: size, dark: dark, overrides: _showcase());
    if (tap != null && find.text(tap).evaluate().isNotEmpty) {
      await tester.tap(find.text(tap).first);
      await settle(tester);
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(
          pixelRatio:
              double.parse(Platform.environment['OC_CAPTURE_SCALE'] ?? '1'));
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  for (final (name, page, tap) in [
    for (final e in pages.entries) (e.key, e.value, null),
    ('finance history', pages['finance']!, 'History'),
    ('planner calendar', pages['planned week']!, 'Calendar'),
  ]) {
    testWidgets('capture $name', (tester) async {
      await shot(tester, '${name}_phone', page(), _phone, tap: tap);
      await shot(tester, '${name}_phone_dark', page(), _phone,
          dark: true, tap: tap);
      await shot(tester, '${name}_desktop', page(), _desktop, tap: tap);
      await shot(tester, '${name}_desktop_dark', page(), _desktop,
          dark: true, tap: tap);
    });
  }
}

final _now = DateTime(2026, 12, 22, 9, 5);

/// A week as a student has it, on a Tuesday morning during a class.
List<Override> _showcase() => [
      clockProvider.overrideWithValue(() => _now),
      academicCalendarProvider.overrideWith((ref) =>
          FixedResource(ref, calendarFixture(term: 'Fall 2026', today: _now))),
      homeProvider.overrideWith((ref) => FixedResource(ref, _student)),
      attendanceProvider.overrideWith((ref) => FixedResource(ref, _classes)),
      advisingProvider.overrideWith((ref) => FixedResource(ref, _offer)),
      courseHistoryProvider
          .overrideWith((ref) => FixedResource(ref, longHistory)),
      examSlotsProvider.overrideWith((ref) async => _exams),
      billProvider.overrideWith((ref) => FixedResource(
          ref,
          billFixture(
              trimester: '2026 Fall', billed: 'Nov-26', paid: '01-Dec-26'))),
      marksOverviewProvider.overrideWith((ref) async => const MarksOverview(
            selected: '263',
            trimesters: [
              TrimesterOption(value: '263', label: '[263] Fall 2026')
            ],
          )),
      markCoursesProvider.overrideWith((ref, _) async => [
            for (final (code, title, section, _, _, _) in _courses)
              TrimesterOption(value: code, label: '$code: $title ($section)'),
          ]),
      classTimesProvider.overrideWith((ref) async => [
            for (final (i, (code, _, _, _, _, _)) in _courses.indexed)
              CourseTimes.fromJson({
                'course': code,
                'initials': 'EFM',
                'schedule': [
                  {'day': 'Saturday', 'time': '', 'room': '${304 + i * 105}'},
                ],
              }),
          ]),
      courseDetailsProvider.overrideWith((ref, key) async => detailsFixture(
          held: _held,
          absent: _absent[_courses.indexWhere((c) => c.$1 == key.course)])),
      facultyWeekProvider.overrideWith((ref, _) async => FacultyWeek.fromJson({
            'slots': [
              for (final (day, time, kind, title) in const [
                ('Saturday', '09:51 AM - 11:10 AM', 'class', 'CSE 4165 (A)'),
                ('Saturday', '11:20 AM - 12:40 PM', 'counselling', null),
                ('Sunday', '08:30 AM - 09:50 AM', 'counselling', null),
                ('Sunday', '02:00 PM - 03:20 PM', 'class', 'CSE 2217 (C)'),
                ('Tuesday', '09:51 AM - 11:10 AM', 'class', 'CSE 4165 (A)'),
                ('Tuesday', '01:00 PM - 02:20 PM', 'counselling', null),
                (
                  'Tuesday',
                  '02:30 PM - 04:00 PM',
                  'office',
                  'Department meeting'
                ),
                ('Wednesday', '02:00 PM - 03:20 PM', 'class', 'CSE 2217 (C)'),
              ])
                {
                  'day': day,
                  'time': time,
                  'kind': kind,
                  'title': title,
                  'room': '919 (B)',
                },
            ],
          })),
    ];

/// Code, title, exam day and slot.
const _nextCourses = [
  ('CSE 3711', 'Computer Networks', 4, 3),
  ('CSE 4325', 'Microprocessors and Microcontrollers', 2, 2),
  ('ECO 4101', 'Economics', 6, 1),
  ('EEE 2113', 'Electrical Circuits', 6, 3),
  ('CSE 4531', 'Computer Security', 6, 3),
  ('CSE 4509', 'Operating Systems', 1, 1),
  ('SOC 2101', 'Society, Technology and Engineering', 1, 3),
  ('CSE 2233', 'Theory of Computation', 7, 2),
  ('BIO 3105', 'Biology for Engineers', 3, 3),
];

final _offer = AdvisingData.fromJson({
  for (final (list, courses) in [
    ('taken', _nextCourses.take(3)),
    ('offered', _nextCourses),
  ])
    list: [
      for (final (code, title, _, _) in courses)
        {'code': code, 'title': title, 'credit': 3},
    ],
});

final _exams = ExamSlotsData.fromJson({
  'sheets': [
    {
      'label': 'Exam Routine BSCSE & BSDS Spring 2027',
      'url': 'https://example.edu/routine',
      'trimester': 'Spring 2027',
      'read_at': '2026-12-22T08:00:00+00:00',
      'times': [
        {'start': 540, 'end': 660},
        {'start': 705, 'end': 825},
        {'start': 870, 'end': 990},
      ],
      'courses': [
        for (final (code, _, day, slot) in _nextCourses)
          {
            'code': code,
            'slots': [
              {'day': day, 'slot': slot}
            ],
            'only_final': code == 'CSE 4531',
          },
        {
          'code': 'PHY 2105',
          'slots': [
            {'day': 7, 'slot': 3}
          ],
        },
      ],
    },
  ],
});

const _courses = [
  (
    'CSE 3421',
    'Software Engineering',
    'A',
    ['Saturday', 'Tuesday'],
    '08:30 AM',
    '09:50 AM'
  ),
  (
    'CSE 3411',
    'System Analysis and Design',
    'C',
    ['Saturday', 'Tuesday'],
    '11:11 AM',
    '12:30 PM'
  ),
  (
    'EEE 2113',
    'Electrical Circuits',
    'B',
    ['Sunday', 'Wednesday'],
    '09:51 AM',
    '11:10 AM'
  ),
  (
    'CSE 3422',
    'Software Engineering Laboratory',
    'A',
    ['Wednesday'],
    '02:00 PM',
    '04:30 PM'
  ),
  (
    'MATH 2205',
    'Probability and Statistics',
    'D',
    ['Sunday', 'Wednesday'],
    '12:31 PM',
    '01:50 PM'
  ),
  (
    'CSE 4000A',
    'Final Year Design Project - I',
    'I',
    ['Saturday'],
    '02:00 PM',
    '04:30 PM'
  ),
];

final _student = HomeSummary.fromJson({
  'name': 'Test Student',
  'roll': '011221000',
  'dob': '1 Jan 2003',
  'blood_group': 'O+',
  'phone': '01700000000',
  'current_term': {'code': '263', 'name': 'Fall 2026'},
  'cgpa': 3.67,
  'completed_credits': 96,
  'current_balance': 12500,
  'advisor': {
    'name': 'Dr. Advisor Name',
    'initial': 'ADN',
    'room': '0421',
    'email': 'advisor@example.edu',
    'phone': '01800000000',
  },
  'routine': [
    for (final (code, title, section, days, start, end) in _courses)
      for (final day in days)
        {
          'day': day,
          'course_code': '$code $title',
          'section': section,
          'start': start,
          'end': end,
        },
  ],
});

/// Classes held of each course, and how many of them were missed.
const _held = 18, _absent = [1, 2, 5, 2, 3, 0];

final _classes = AttendanceData.fromJson({
  'courses': [
    for (final (i, (code, title, section, _, _, _)) in _courses.indexed)
      {
        'course_code': code,
        'title': title,
        'section': section,
        'absent': _absent[i],
        'present': _held - _absent[i],
        'total_held': _held,
      },
  ],
});
