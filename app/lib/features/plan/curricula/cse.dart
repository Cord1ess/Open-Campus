// What a CSE degree is made of, from the three curricula UIU's CSE department has
// published: with 137 credits, with 138, and the one of March 2026 with 141, "for
// the students of Summer 2026 and onwards". Older students "can take the new
// courses and also do their majors from the new majors".
//
// What the department asks for before a course is from its course offering for
// Spring 2027 (signed 15 December 2026), compared with the one for Summer 2026 and
// the curriculum of 2026. It changes from time to time: CSE 4509 had prerequisites
// before. So it is only ever a warning.
//
// Left out: CSE 4327, which the sheet says requires itself.

import '../curriculum.dart';
import '../prerequisites.dart';

const _language = CourseGroup('Language', 6, ['ENG 1011', 'ENG 1013']);
const _general =
    CourseGroup('General education', 8, ['SOC 2101', 'PMG 4101', 'BDS 1201']);
const _science =
    CourseGroup('Basic sciences', 7, ['PHY 2105', 'PHY 2106', 'BIO 3105']);
const _maths = CourseGroup(
    'Mathematics', 12, ['MATH 1151', 'MATH 2183', 'MATH 2201', 'MATH 2205']);
const _engineering = CourseGroup(
    'Other engineering', 10, ['EEE 2113', 'EEE 2123', 'EEE 2124', 'EEE 4261']);
const _hardware = CourseGroup('Hardware', 11,
    ['CSE 1325', 'CSE 1326', 'CSE 3313', 'CSE 4325', 'CSE 4326']);
const _logic = CourseGroup('Logic and algorithms', 14, [
  'CSE 2213', 'CSE 2215', 'CSE 2216', 'CSE 2217', 'CSE 2218', 'CSE 2233', //
]);
const _software = CourseGroup(
    'Software', 8, ['CSE 3411', 'CSE 3412', 'CSE 3421', 'CSE 3422']);
const _project = CourseGroup(
    'Final year project', 6, ['CSE 4000A', 'CSE 4000B', 'CSE 4000C'],
    isProject: true);

const _programming = [
  'CSE 1110', 'CSE 1111', 'CSE 1112', 'CSE 1115', 'CSE 1116', 'CSE 2118', //
];
const _systems = [
  'CSE 3521', 'CSE 3522', 'CSE 4509', 'CSE 4510', 'CSE 3711', 'CSE 3712', //
  'CSE 4531', 'CSE 3811', 'CSE 3812',
];
const _optional = [
  'ECO 4101', 'SOC 4101', 'ACT 2111', 'IPE 3401', 'TEC 2499', 'PSY 2101', //
  'BDS 2201', 'BAN 2501',
];
const _moreOptional = [
  'SOC 4301', 'FLN 1101', 'SWL 4101', 'BHV 2101', 'URC 1101', //
];

const _olderMajors = [
  Major('Computational Theory', 3, [
    'CSE 4601', 'CSE 4633', 'CSE 4655', 'CSE 4611', 'CSE 4613', 'CSE 4621', //
  ]),
  Major('Network and Communications', 3, [
    'CSE 3715', 'CSE 4759', 'CSE 4793', 'CSE 4783', 'CSE 4777', 'CSE 4763', //
  ]),
  Major('Systems', 3, [
    'CSE 4547', 'CSE 4519', 'CSE 4523', 'CSE 4621', 'CSE 4587', 'CSE 4567', //
  ]),
  Major('Data Science', 3, [
    'CSE 4889', 'CSE 4891', 'CSE 4893', 'CSE 4883', 'CSE 4817', //
  ]),
  Major('Software Engineering', 3, [
    'CSE 4451', 'CSE 4435', 'CSE 4165', 'CSE 4181', 'CSE 4495', 'CSE 4485', //
  ]),
  Major('Hardware', 3, [
    'CSE 4329', 'CSE 4379', 'CSE 4327', 'CSE 4337', 'CSE 4397', //
  ]),
  Major('Information and Communication Technology', 3, [
    'CSE 4941', 'CSE 4943', 'CSE 4763', 'CSE 4165', 'CSE 4181', 'CSE 4945', //
    'CSE 4949', 'CSE 4587', 'CSE 4495',
  ]),
];

const _majors2026 = [
  Major('Network and Cyber Security', 4, [
    'CSE 4121', 'CSE 4759', 'CSE 4123', 'CSE 4125', 'CSE 4127', 'CSE 4129', //
    'CSE 4131', 'CSE 3715', 'CSE 4199', 'CSE 4793', 'CSE 4783', 'CSE 4777',
    'CSE 4943', 'CSE 4949', 'CSE 3542',
  ]),
  Major('Software Engineering', 4, [
    'CSE 4435', 'CSE 4181', 'CSE 4495', 'CSE 4587', 'CSE 4567', 'CSE 4413', //
    'CSE 4611', 'CSE 4123', 'CSE 4945', 'CSE 4871', 'CSE 4299', 'CSE 4133',
    'CSE 4451', 'CSE 4485', 'CSE 4519', 'CSE 4523', 'CSE 4621', 'CSE 4601',
    'CSE 4633', 'CSE 4655', 'CSE 4547', 'CSE 4613', 'CSE 4949', 'CSE 3542',
  ]),
  Major('Embedded System and Robotics', 4, [
    'CSE 4379', 'CSE 4337', 'CSE 4399', 'CSE 4327', 'CSE 4853', 'CSE 4819', //
    'CSE 4813', 'CSE 4815', 'CSE 4329', 'CSE 4397', 'CSE 3542',
  ]),
  Major('Business System Engineering', 4, [
    'CSE 4133', 'CSE 4891', 'CSE 4871', 'CSE 4823', 'CSE 4817', 'CSE 4821', //
    'CSE 4945', 'CSE 4451', 'CSE 4941', 'CSE 4765', 'CSE 4949', 'CSE 4499',
    'CSE 3542',
  ]),
  Major('AI and Data Science', 4, [
    'CSE 4811', 'CSE 4813', 'CSE 4815', 'CSE 4893', 'CSE 4883', 'CSE 4819', //
    'CSE 4891', 'CSE 4871', 'CSE 4817', 'CSE 4825', 'CSE 4949', 'CSE 4599',
    'CSE 3542',
  ]),
];

const _needs = {
  'ENG 1013': ['ENG 1011'],
  'CSE 1111': ['CSE 1110'],
  'CSE 1112': ['CSE 1110'],
  'MATH 2183': ['MATH 1151'],
  'MATH 2201': ['MATH 1151'],
  'MATH 2205': ['MATH 1151'],
  'CSE 2215': ['CSE 1111'],
  'CSE 2216': ['CSE 1112'],
  'CSE 1115': ['CSE 2215'],
  'CSE 1116': ['CSE 2216'],
  'CSE 4165': ['CSE 1115', 'CSE 1116'],
  'CSE 2217': ['CSE 2215'],
  'CSE 2218': ['CSE 2216'],
  'CSE 3521': ['CSE 2215'],
  'CSE 3522': ['CSE 2216'],
  'EEE 2123': ['EEE 2113'],
  'CSE 3313': ['CSE 1325'],
  'CSE 2118': ['CSE 1116'],
  'CSE 3811': ['MATH 2205', 'CSE 2217'],
  'CSE 3812': ['MATH 2205', 'CSE 2218'],
  'CSE 3411': ['CSE 3521'],
  'CSE 3412': ['CSE 3522'],
  'CSE 4325': ['CSE 3313'],
  'CSE 4326': ['EEE 2124'],
  'CSE 3421': ['CSE 3411'],
  'CSE 3422': ['CSE 3412'],
  'CSE 4889': ['CSE 3811', 'CSE 3812'],
  'PMG 4101': ['CSE 3411'],
  'CSE 3711': ['CSE 2217'],
  'CSE 4531': ['CSE 3711', 'CSE 4509'],
  'CSE 4000B': ['CSE 4000A'],
  'CSE 4000C': ['CSE 4000A', 'CSE 4000B'],
  'CSE 4125': ['CSE 4531'],
  'CSE 4121': ['CSE 4531'],
  'CSE 4777': ['CSE 4531'],
  'CSE 4587': ['CSE 4509', 'CSE 3711'],
  'CSE 4181': ['CSE 4165'],
  'CSE 4495': ['CSE 3421'],
  'CSE 4379': ['CSE 4325'],
  'CSE 4337': ['CSE 4325'],
  'CSE 4813': ['CSE 4889'],
  'CSE 4815': ['CSE 4889'],
  'CSE 4817': ['CSE 4889'],
  'CSE 4883': ['CSE 4889'],
  'CSE 4811': ['CSE 4889'],
  'CSE 4133': ['CSE 3411'],
  'CSE 4949': ['CSE 3421'],
};

const _minimumCredits = {'CSE 4000A': 85.0, 'CSE 4451': 70.0};

final _prerequisites = Prerequisites(_needs, minimumCredits: _minimumCredits);

const _majorRule = 'You need no major to graduate.';

/// The oldest first.
final cseCurricula = [
  Curriculum(
    137,
    [
      _language,
      _general,
      const CourseGroup('General education, optional', 6, _optional, choose: 2),
      const CourseGroup('University course', 2, ['URC 1103']),
      ..._older,
    ],
    _olderMajors,
    newerMajors: _majors2026,
    label: '137',
    prerequisites: _prerequisites,
    majorRule: _majorRule,
  ),
  Curriculum(
    138,
    [
      _language,
      _general,
      const CourseGroup('General education, optional', 9,
          [..._optional, ..._moreOptional, 'MKT 4313'],
          choose: 3),
      ..._older,
    ],
    _olderMajors,
    newerMajors: _majors2026,
    label: '138',
    prerequisites: _prerequisites,
    majorRule: _majorRule,
  ),
  Curriculum(
    141,
    [
      _language,
      _general,
      CourseGroup(
          'General education, optional',
          9,
          [
            for (final c in [..._optional, ..._moreOptional])
              c == 'TEC 2499' ? 'GED 4003' : c,
          ],
          choose: 3),
      _science,
      _maths,
      _engineering,
      const CourseGroup('Programming', 13, [..._programming, 'CSE 4165']),
      _hardware,
      _logic,
      _software,
      const CourseGroup('Systems', 22, [..._systems, 'CSE 4889']),
      _electivesOf(_majors2026),
      _project,
    ],
    _majors2026,
    from: 262,
    label: '141',
    prerequisites: _prerequisites,
    majorRule: _majorRule,
  ),
];

final _older = [
  _science,
  _maths,
  _engineering,
  const CourseGroup('Programming', 10, _programming),
  const CourseGroup('Programming, optional', 3, ['CSE 4165', 'CSE 4181'],
      choose: 1),
  _hardware,
  _logic,
  _software,
  const CourseGroup('Systems', 19, _systems),
  _electivesOf(const [..._olderMajors, ..._majors2026]),
  _project,
];

CourseGroup _electivesOf(List<Major> majors) => CourseGroup(
    electiveGroup, 15, {for (final m in majors) ...m.courses}.toList(),
    choose: 5);
