// EEE, from the two curricula on the website of its department.

import '../curriculum.dart';
import '../prerequisites.dart';

const _majorRule =
    'Three courses of one area are your major. The other two are '
    'from two other areas.';

const _basicSciences = CourseGroup('Basic sciences', 26, [
  'PHY 1101', 'PHY 1103', 'PHY 1104', 'CHE 2101', 'CHE 2102', 'MAT 1101', //
  'MAT 1103', 'MAT 2105', 'MAT 2107', 'MAT 2109',
]);
const _otherEngineering =
    CourseGroup('Other engineering', 7, ['EEE 2401', 'EEE 2402', 'IPE 4101']);
const _fundamentals = CourseGroup(
    'Fundamentals', 8, ['EEE 1001', 'EEE 1003', 'EEE 1004', 'EEE 2000']);
const _electronics = CourseGroup('Electronics', 18, [
  'EEE 2101', 'EEE 2103', 'EEE 2104', 'EEE 2105', 'EEE 2106', 'EEE 3107', //
  'EEE 4109', 'EEE 4110',
]);
const _power = CourseGroup('Power', 16, [
  'EEE 2200', 'EEE 2201', 'EEE 2203', 'EEE 2204', 'EEE 3205', 'EEE 3206', //
  'EEE 3207', 'EEE 3208',
]);
const _communication = CourseGroup('Communication', 17, [
  'EEE 2301', 'EEE 3303', 'EEE 3305', 'EEE 3307', 'EEE 3308', 'EEE 3309', //
  'EEE 3310',
]);
const _computer =
    CourseGroup('Computer', 5, ['EEE 3400', 'EEE 3403', 'EEE 3404']);
const _electives = CourseGroup(
    'Electives',
    15,
    [
      'EEE 4111', 'EEE 4113', 'EEE 4115', 'EEE 4117', 'EEE 4119', 'EEE 4127', //
      'EEE 4121', 'EEE 4123', 'EEE 4225', 'EEE 4211', 'EEE 4213', 'EEE 4219',
      'EEE 4221', 'EEE 4223', 'EEE 4227', 'EEE 4215', 'EEE 4217', 'EEE 4313',
      'EEE 4317', 'EEE 4319', 'EEE 4321', 'EEE 4323', 'EEE 4325', 'EEE 4327',
      'EEE 4329', 'EEE 4331', 'EEE 4333', 'EEE 4335', 'EEE 4339', 'EEE 4341',
      'EEE 4311', 'EEE 4315', 'EEE 4337', 'EEE 4411', 'EEE 4415', 'EEE 4419',
      'EEE 4421', 'EEE 4413', 'EEE 4417', 'EEE 4423', 'EEE 4513', 'EEE 4515',
      'EEE 4517', 'EEE 4519', 'EEE 4511',
    ],
    choose: 5);
const _electiveLaboratories = CourseGroup(
    'Elective laboratories',
    2,
    [
      'EEE 4122', 'EEE 4124', 'EEE 4226', 'EEE 4216', 'EEE 4218', 'EEE 4312', //
      'EEE 4316', 'EEE 4338', 'EEE 4414', 'EEE 4418', 'EEE 4424', 'EEE 4512',
    ],
    choose: 2);
const _finalYearProject = CourseGroup(
    'Final year project', 6, ['EEE 4901', 'EEE 4902', 'EEE 4903'],
    isProject: true);

const _majors = [
  Major('Electronics', 3, [
    'EEE 4111', 'EEE 4113', 'EEE 4115', 'EEE 4117', 'EEE 4119', 'EEE 4127', //
    'EEE 4121', 'EEE 4123', 'EEE 4225',
  ]),
  Major('Power', 3, [
    'EEE 4211', 'EEE 4213', 'EEE 4219', 'EEE 4221', 'EEE 4223', 'EEE 4227', //
    'EEE 4215', 'EEE 4217', 'EEE 4225',
  ]),
  Major('Communication', 3, [
    'EEE 4313', 'EEE 4317', 'EEE 4319', 'EEE 4321', 'EEE 4323', 'EEE 4325', //
    'EEE 4327', 'EEE 4329', 'EEE 4331', 'EEE 4333', 'EEE 4335', 'EEE 4339',
    'EEE 4341', 'EEE 4311', 'EEE 4315', 'EEE 4337',
  ]),
  Major('Computer', 3, [
    'EEE 4411', 'EEE 4415', 'EEE 4419', 'EEE 4421', 'EEE 4413', 'EEE 4417', //
    'EEE 4423',
  ]),
  Major('Embedded Systems and Robotics', 3, [
    'EEE 4513', 'EEE 4515', 'EEE 4517', 'EEE 4519', 'EEE 4511', //
  ]),
];

const _needs = {
  'ENG 1013': ['ENG 1011'],
  'PHY 1103': ['PHY 1101'],
  'PHY 1104': ['PHY 1101'],
  'MAT 1103': ['MAT 1101'],
  'MAT 2105': ['MAT 1103'],
  'MAT 2107': ['MAT 1103'],
  'MAT 2109': ['MAT 1103'],
  'EEE 1003': ['EEE 1001'],
  'EEE 1004': ['EEE 1001'],
  'EEE 2000': ['EEE 1003'],
  'EEE 2101': ['EEE 1003'],
  'EEE 2103': ['EEE 2101'],
  'EEE 2104': ['EEE 2101'],
  'EEE 2105': ['EEE 2101'],
  'EEE 2106': ['EEE 2101'],
  'EEE 3107': ['PHY 1103', 'MAT 2107'],
  'EEE 4109': ['EEE 2103', 'EEE 2301'],
  'EEE 4110': ['EEE 2103', 'EEE 2301'],
  'EEE 2200': ['EEE 1003'],
  'EEE 2201': ['EEE 1003'],
  'EEE 2203': ['EEE 2201'],
  'EEE 2204': ['EEE 2201'],
  'EEE 3205': ['EEE 2203'],
  'EEE 3206': ['EEE 2203'],
  'EEE 3207': ['EEE 2103', 'EEE 2203'],
  'EEE 3208': ['EEE 2103', 'EEE 2203'],
  'EEE 2301': ['MAT 2107', 'EEE 1003'],
  'EEE 3303': ['EEE 2301'],
  'EEE 3305': ['PHY 1103', 'MAT 2109'],
  'EEE 3307': ['EEE 2301', 'EEE 3303'],
  'EEE 3308': ['EEE 2301', 'EEE 3303'],
  'EEE 3309': ['EEE 2301'],
  'EEE 3310': ['EEE 2301'],
  'EEE 3400': ['MAT 2105', 'EEE 2000'],
  'EEE 3403': ['EEE 2401', 'EEE 2105'],
  'EEE 3404': ['EEE 2401', 'EEE 2105'],
  'EEE 4111': ['EEE 3107'],
  'EEE 4113': ['CHE 2101', 'EEE 2103'],
  'EEE 4115': ['EEE 3107'],
  'EEE 4117': ['EEE 2103'],
  'EEE 4119': ['EEE 3107'],
  'EEE 4121': ['EEE 2401', 'EEE 2105'],
  'EEE 4123': ['EEE 2103'],
  'EEE 4225': ['EEE 2203', 'EEE 2103'],
  'EEE 4211': ['EEE 3205'],
  'EEE 4213': ['EEE 3205'],
  'EEE 4219': ['EEE 3205'],
  'EEE 4221': ['EEE 2203'],
  'EEE 4223': ['EEE 3205'],
  'EEE 4227': ['EEE 3205'],
  'EEE 4215': ['EEE 3205'],
  'EEE 4217': ['EEE 3205'],
  'EEE 4313': ['EEE 3305', 'EEE 3307'],
  'EEE 4317': ['EEE 3307'],
  'EEE 4319': ['EEE 3307'],
  'EEE 4321': ['EEE 3305'],
  'EEE 4323': ['EEE 3305', 'EEE 3307'],
  'EEE 4325': ['EEE 3307', 'EEE 3309'],
  'EEE 4327': ['EEE 3309'],
  'EEE 4329': ['EEE 3307'],
  'EEE 4331': ['EEE 3309'],
  'EEE 4333': ['EEE 3307'],
  'EEE 4335': ['EEE 3303', 'EEE 3307'],
  'EEE 4339': ['EEE 3307'],
  'EEE 4341': ['EEE 3307'],
  'EEE 4311': ['EEE 3305'],
  'EEE 4315': ['EEE 3307'],
  'EEE 4337': ['EEE 3307'],
  'EEE 4411': ['EEE 3403'],
  'EEE 4415': ['EEE 2105'],
  'EEE 4419': ['EEE 3307', 'EEE 3403'],
  'EEE 4413': ['EEE 2401', 'EEE 3307'],
  'EEE 4417': ['EEE 3403'],
  'EEE 4423': ['EEE 2401'],
  'EEE 4513': ['EEE 3403'],
  'EEE 4515': ['EEE 3403'],
  'EEE 4517': ['EEE 3403'],
  'EEE 4519': ['EEE 3403'],
  'EEE 4511': ['EEE 3403'],
  'EEE 4122': ['EEE 2401', 'EEE 2105'],
  'EEE 4124': ['EEE 2103'],
  'EEE 4226': ['EEE 2203', 'EEE 2103'],
  'EEE 4216': ['EEE 3205'],
  'EEE 4218': ['EEE 3205'],
  'EEE 4312': ['EEE 3305'],
  'EEE 4316': ['EEE 3307'],
  'EEE 4338': ['EEE 3307'],
  'EEE 4414': ['EEE 2401', 'EEE 3307'],
  'EEE 4418': ['EEE 3403'],
  'EEE 4424': ['EEE 2401'],
  'EEE 4512': ['EEE 3403'],
};

/// The oldest first.
final eeeCurricula = [
  Curriculum(
    140,
    [
      const CourseGroup('General education', 17, [
        'ENG 1011', 'ENG 1013', 'URC 1103', 'SOC 3101', 'GED 4000',
        'ACT 3101', //
        'BDS 1201',
      ]),
      const CourseGroup(
          'General education, optional', 3, ['BAN 2501', 'ECO 2101'],
          choose: 1),
      _basicSciences,
      _otherEngineering,
      _fundamentals,
      _electronics,
      _power,
      _communication,
      _computer,
      _electives,
      _electiveLaboratories,
      _finalYearProject,
    ],
    _majors,
    from: 211,
    label: '2021–2022',
    prerequisites: Prerequisites(_needs),
    majorRule: _majorRule,
  ),
  Curriculum(
    140,
    [
      const CourseGroup('General education', 17, [
        'ENG 1011', 'ENG 1013', 'SOC 3101', 'GED 4001', 'ACT 3101',
        'BDS 1201', //
      ]),
      const CourseGroup('General education, optional', 3,
          ['BAN 2501', 'ECO 2101', 'URC 1101'],
          choose: 1),
      _basicSciences,
      _otherEngineering,
      _fundamentals,
      _electronics,
      _power,
      _communication,
      _computer,
      _electives,
      _electiveLaboratories,
      _finalYearProject,
    ],
    _majors,
    from: 231,
    label: 'Since 2023',
    prerequisites: Prerequisites(_needs),
    majorRule: _majorRule,
  ),
];
