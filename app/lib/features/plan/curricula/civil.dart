// Civil Engineering, from the two curricula on the website of its department. They
// differ in the final project.

import '../curriculum.dart';
import '../prerequisites.dart';

const _majorRule = 'You take two courses from each of two areas.';

const _language = CourseGroup('Language', 6, ['ENG 1011', 'ENG 1013']);
const _mathematics = CourseGroup('Mathematics', 12, [
  'MATH 1101', 'MATH 1201', 'MATH 2101', 'MATH 2103', //
]);
const _generalEducation = CourseGroup('General education', 2, ['BDS 1201']);
const _generalEducationOptional = CourseGroup(
    'General education, optional',
    9,
    [
      'SDV 1107', 'ACT 2111', 'ECO 4101', 'IPE 3401', 'PSY 2101', 'BAN 2501', //
      'URC 1101', 'MGT 3107', 'SOC 4101',
    ],
    choose: 3);
const _basicSciences = CourseGroup('Basic sciences', 9, [
  'PHY 1201', 'CHEM 1211', 'PHY 1202', 'CHEM 1212', //
]);
const _civilEngineeringBasics = CourseGroup('Civil engineering basics', 37.5, [
  'CE 1101', 'CE 1201', 'CE 2101', 'CE 2111', 'CE 2171', 'CE 2201', //
  'CE 2203', 'CE 2211', 'CE 1100', 'CE 1200', 'CE 1202', 'CE 2100',
  'CE 2102', 'CE 2104', 'CE 2172', 'CE 2200', 'CE 2212',
]);
const _civilEngineeringCore = CourseGroup('Civil engineering core', 49.5, [
  'CE 3111', 'CE 3113', 'CE 3211', 'CE 4111', 'CE 3112', 'CE 3212', //
  'CE 4110', 'CE 3131', 'CE 3231', 'CE 3132', 'CE 3241', 'CE 4141',
  'CE 3242', 'CE 3251', 'CE 4151', 'CE 4152', 'CE 2271', 'CE 3171',
  'CE 4171', 'CE 3172',
]);
const _electives = CourseGroup(
    'Electives',
    8,
    [
      'CE 4211', 'CE 4213', 'CE 4215', 'CE 4217', 'CE 4219', 'CE 4221', //
      'CE 4231', 'CE 4233', 'CE 4235', 'CE 4241', 'CE 4243', 'CE 4245',
      'CE 4251', 'CE 4253', 'CE 4255', 'CE 4271', 'CE 4273', 'CE 4275',
      'CE 4277', 'CE 4279',
    ],
    choose: 4);
const _civilEngineeringPractice = CourseGroup(
    'Civil engineering practice', 7.5, ['CE 3201', 'CE 4201', 'CE 4202']);
const _otherEngineering =
    CourseGroup('Other engineering', 5, ['EEE 1201', 'CSE 2100', 'ARCH 3200']);

const _majors = [
  Major('Structural Engineering', 2, [
    'CE 4211', 'CE 4213', 'CE 4215', 'CE 4217', 'CE 4219', 'CE 4221', //
  ]),
  Major('Environmental Engineering', 2, ['CE 4231', 'CE 4233', 'CE 4235']),
  Major('Geotechnical Engineering', 2, ['CE 4241', 'CE 4243', 'CE 4245']),
  Major('Transportation Engineering', 2, ['CE 4251', 'CE 4253', 'CE 4255']),
  Major('Water Resources Engineering', 2, [
    'CE 4271', 'CE 4273', 'CE 4275', 'CE 4277', 'CE 4279', //
  ]),
];

const _needs = {
  'ENG 1013': ['ENG 1011'],
  'MATH 1201': ['MATH 1101'],
  'CE 2111': ['CE 1101'],
  'CE 2211': ['CE 2111'],
  'CE 3111': ['CE 2111'],
  'CE 3211': ['CE 2211'],
  'CE 4111': ['CE 3111'],
  'CE 3112': ['CE 3113'],
  'CE 4141': ['CE 3241'],
  'CE 4100B': ['CE 4100A'],
  'CE 4100C': ['CE 4100B'],
};

final _needs2020 = {
  ..._needs,
  'CE 4000B': ['CE 4000A'],
};

/// The oldest first.
final civilCurricula = [
  Curriculum(
    151.5,
    [
      _language,
      _mathematics,
      _generalEducation,
      _generalEducationOptional,
      _basicSciences,
      _civilEngineeringBasics,
      _civilEngineeringCore,
      _electives,
      _civilEngineeringPractice,
      _otherEngineering,
      const CourseGroup('Final year project', 6, ['CE 4000A', 'CE 4000B'],
          isProject: true),
    ],
    _majors,
    from: 201,
    label: '2020–2024',
    prerequisites: Prerequisites(_needs2020),
    majorRule: _majorRule,
  ),
  Curriculum(
    151.5,
    [
      _language,
      _mathematics,
      _generalEducation,
      _generalEducationOptional,
      _basicSciences,
      _civilEngineeringBasics,
      _civilEngineeringCore,
      _electives,
      _civilEngineeringPractice,
      _otherEngineering,
      const CourseGroup(
          'Final year project', 6, ['CE 4100A', 'CE 4100B', 'CE 4100C'],
          isProject: true),
    ],
    _majors,
    from: 251,
    label: 'Since 2025',
    prerequisites: Prerequisites(_needs),
    majorRule: _majorRule,
  ),
];
