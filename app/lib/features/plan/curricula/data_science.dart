// Data Science, from the curriculum on the website of UIU.

import '../curriculum.dart';
import '../prerequisites.dart';

const _needs = {
  'ENG 1013': ['ENG 1011'],
  'MATH 1153': ['MATH 1151'],
  'DS 1115': ['DS 1501'],
  'DS 1116': ['DS 1501', 'DS 1502'],
  'DS 3101': ['MATH 2107', 'MATH 2205'],
  'DS 4523': ['MATH 2107', 'MATH 2205'],
  'DS 2251': ['MATH 2107', 'MATH 2205'],
  'CSE 2217': ['CSE 2215'],
  'CSE 2218': ['CSE 2215', 'CSE 2216'],
  'DS 4211': ['DS 4889'],
  'DS 4491': ['DS 4889'],
  'DS 4000B': ['DS 4000A'],
  'DS 4000C': ['DS 4000B'],
};

/// The oldest first.
final dataScienceCurricula = [
  Curriculum(
    138,
    [
      const CourseGroup('Language', 6, ['ENG 1011', 'ENG 1013']),
      const CourseGroup(
          'Basic sciences', 7, ['PHY 2105', 'PHY 2106', 'BIO 3105']),
      const CourseGroup('General education', 2, ['BDS 1201']),
      const CourseGroup(
          'General education, optional',
          9,
          [
            'SOC 2101', 'TEC 2499', 'ECO 4101', 'PMG 4101', 'ACT 2111',
            'SOC 4101', //
            'IPE 3401', 'BAN 2501', 'URC 1101', 'SOC 4301', 'FLN 1101',
            'SWL 4101',
            'BHV 2101', 'MKT 4313', 'PSY 2101',
          ],
          choose: 3),
      const CourseGroup('Mathematics', 12, [
        'MATH 1151', 'MATH 1153', 'MATH 2107', 'MATH 2205', //
      ]),
      const CourseGroup(
          'Programming', 8, ['DS 1501', 'DS 1502', 'DS 1115', 'DS 1116']),
      const CourseGroup('Statistics', 9, ['DS 3101', 'DS 4523', 'DS 2251']),
      const CourseGroup('Computing', 15, [
        'CSE 2213', 'CSE 2215', 'CSE 2216', 'CSE 2217', 'CSE 2218',
        'CSE 3521', //
        'CSE 3522',
      ]),
      const CourseGroup(
          'Systems, optional',
          6,
          [
            'CSE 4511', 'CSE 3411', 'CSE 3421', 'CSE 4197', 'CSE 4587',
            'CSE 4531', //
          ],
          choose: 2),
      const CourseGroup('Data science and analytics', 34, [
        'DS 1101', 'DS 3885', 'DS 4217', 'DS 3521', 'DS 3522', 'DS 4891', //
        'DS 4892', 'DS 4889', 'DS 4817', 'DS 4211', 'DS 4491', 'DS 3881',
        'DS 3120',
      ]),
      const CourseGroup(
          'Electives, advanced',
          12,
          [
            'DS 4213', 'DS 4215', 'DS 4219', 'DS 4221', 'DS 4223', 'DS 4225', //
            'DS 4227', 'DS 4229', 'CSE 4337', 'CSE 3811', 'DS 4821', 'DS 4823',
            'DS 4825', 'DS 4921',
          ],
          choose: 4),
      const CourseGroup(
          'Electives, applications',
          12,
          [
            'DS 4111', 'DS 4113', 'DS 4115', 'DS 4117', 'DS 4119', 'DS 4121', //
            'DS 4123', 'DS 4125', 'DS 4127', 'DS 4129', 'DS 4131', 'DS 4923',
          ],
          choose: 4),
      const CourseGroup(
          'Final year project', 6, ['DS 4000A', 'DS 4000B', 'DS 4000C'],
          isProject: true),
    ],
    const [],
    from: 233,
    label: 'Since Fall 2023',
    prerequisites: Prerequisites(_needs),
  ),
];
