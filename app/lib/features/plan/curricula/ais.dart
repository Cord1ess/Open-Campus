// BBA in Accounting and Information Systems, from the lists of courses on the
// website of UIU's business school.

import '../curriculum.dart';
import '../prerequisites.dart';

const _core = CourseGroup('Core', 69, [
  'BUS 1102', 'AIS 1201', 'AIS 1302', 'MGT 1307', 'QNT 2105', 'LAW 2106', //
  'BUS 2112', 'AIS 2204', 'MGT 2208', 'AIS 2305', 'AIS 2306', 'FIN 2319',
  'MKT 2320', 'AIS 3107', 'FIN 3123', 'AIS 3208', 'AIS 3209', 'QNT 3307',
  'LAW 3328', 'AIS 4103', 'AIS 4208', 'AIS 4301', 'MGT 4356',
]);
const _internshipOrProject =
    CourseGroup('Internship or project', 3, ['AIS 4441'], isProject: true);

const _needs = {
  'AIS 1302': ['AIS 1201'],
  'MGT 1307': ['ENG 1011', 'BUS 1102'],
  'QNT 2105': ['QNT 1104'],
  'LAW 2106': ['ENG 1011'],
  'BUS 2112': ['ENG 1013'],
  'AIS 2204': ['AIS 1302'],
  'MGT 2208': ['MGT 1307'],
  'AIS 2305': ['AIS 2204'],
  'AIS 2306': ['AIS 2204'],
  'FIN 2319': ['AIS 1201', 'QNT 1104'],
  'MKT 2320': ['SOC 1105', 'ECN 2111'],
  'AIS 3107': ['AIS 2204'],
  'FIN 3123': ['FIN 2319', 'AIS 2204'],
  'AIS 3208': ['AIS 2204'],
  'AIS 3209': ['AIS 2305'],
  'QNT 3307': ['QNT 1202'],
  'LAW 3328': ['LAW 2106'],
  'AIS 4103': ['AIS 3208', 'AIS 2204'],
  'AIS 4208': ['AIS 3107'],
  'AIS 4301': ['AIS 4103', 'AIS 3107'],
  'MGT 4356': ['MGT 2208', 'MKT 2320', 'FIN 3123'],
  'ENG 1013': ['ENG 1011'],
  'SOC 1105': ['ENG 1013'],
  'QNT 1202': ['QNT 1104'],
  'ECN 2111': ['QNT 1104'],
  'ECN 2214': ['ECN 2111'],
  'MIS 2218': ['CST 1303'],
  'CST 2321': ['QNT 3307', 'MIS 2218'],
  'BUS 3339': ['QNT 3307'],
  'AIS 3310': ['AIS 3107', 'MIS 2218'],
  'IBS 3121': ['ECN 2214'],
  'MGT 3225': ['MIS 2218', 'MKT 2320'],
  'AIS 4302': ['AIS 2306', 'AIS 4103'],
  'AIS 4303': ['AIS 3107'],
  'FIN 4117': ['FIN 3123'],
  'FIN 4218': ['FIN 3123'],
  'AIS 4346': ['LAW 2106'],
  'MIS 3124': ['CST 2321'],
  'MIS 3231': ['MIS 2220'],
  'BUS 4201': ['MGT 2208', 'MKT 2320'],
  'AIS 4350': ['AIS 3208', 'AIS 4103'],
  'MGT 4132': ['QNT 1202', 'QNT 2105'],
  'FIN 4331': ['FIN 3123'],
  'AIS 4352': ['AIS 2306'],
  'MIS 2220': ['MIS 2218'],
  'AIS 4353': ['AIS 2306', 'AIS 4103', 'CST 2321'],
};

final _needs2021 = {
  ..._needs,
  'MKT 2320': ['SOC 1105'],
  'QNT 3307': ['QNT 1202', 'QNT 2105'],
  'MGT 4356': ['MGT 2208'],
  'MGT 3225': ['MGT 1307', 'CST 1303', 'CST 2321', 'MKT 2320'],
  'MIS 3231': ['MIS 3124'],
};

/// The oldest first.
final aisCurricula = [
  Curriculum(
    124,
    [
      _core,
      const CourseGroup('University courses', 10,
          ['ENG 1011', 'ENG 1013', 'URC 1103', 'BDS 1201']),
      const CourseGroup('General education', 27, [
        'QNT 1104', 'SOC 1105', 'QNT 1202', 'CST 1303', 'ECN 2111',
        'ECN 2214', //
        'MIS 2218', 'CST 2321', 'BUS 4201',
      ]),
      const CourseGroup(
          'Open electives',
          15,
          [
            'IBS 3121', 'MGT 3225', 'AIS 4302', 'AIS 4303', 'FIN 4117',
            'FIN 4218', //
            'AIS 4346', 'MIS 3124', 'MIS 3231', 'BNG 1102',
          ],
          choose: 5),
      _internshipOrProject,
    ],
    const [],
    from: 211,
    label: '2021–2022',
    prerequisites:
        Prerequisites(_needs2021, minimumCredits: const {'AIS 4441': 114}),
  ),
  Curriculum(
    125,
    [
      _core,
      const CourseGroup(
          'University courses', 8, ['ENG 1011', 'ENG 1013', 'BDS 1201']),
      const CourseGroup('General education', 30, [
        'QNT 1104', 'SOC 1105', 'QNT 1202', 'CST 1303', 'ECN 2111',
        'ECN 2214', //
        'MIS 2218', 'CST 2321', 'BUS 3339', 'AIS 3310',
      ]),
      const CourseGroup(
          'Open electives',
          15,
          [
            'IBS 3121', 'MGT 3225', 'AIS 4302', 'AIS 4303', 'FIN 4117',
            'FIN 4218', //
            'AIS 4346', 'MIS 3124', 'MIS 3231', 'BNG 1102', 'BUS 4201',
            'AIS 4350',
            'URC 1101', 'MGT 4132', 'FIN 4331', 'AIS 4352', 'MIS 2220',
            'AIS 4353',
          ],
          choose: 5),
      _internshipOrProject,
    ],
    const [],
    from: 231,
    label: 'Since 2023',
    prerequisites:
        Prerequisites(_needs, minimumCredits: const {'AIS 4441': 116}),
  ),
];
