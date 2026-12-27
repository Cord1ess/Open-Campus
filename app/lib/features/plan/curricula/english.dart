// English, from the curriculum its department shows in December 2026. The page
// doesn't say since when it is valid.

import '../curriculum.dart';
import '../prerequisites.dart';

const _needs = {
  'ENG 1013': ['ENG 1011'],
  'ENG 1202': ['ENG 1103'],
  'ENG 1203': ['ENG 1102'],
  'ENG 1205': ['ENG 1102'],
  'ENG 2101': ['ENG 1102', 'ENG 1203', 'ENG 1205'],
  'ENG 2201': ['ENG 1102', 'ENG 1203', 'ENG 1205'],
  'ENG 2102': ['ENG 1102'],
  'ENG 2103': ['ENG 1102'],
  'ENG 2202': ['ENG 1103'],
  'ENG 2203': ['ENG 1102'],
  'ENG 3101': ['ENG 1102'],
  'ENG 3201': ['ENG 1203', 'ENG 1205'],
  'ENG 3102': ['ENG 1103'],
  'ENG 3202': ['ENG 3203'],
  'ENG 3105': ['ENG 2204'],
  'ENG 3206': ['ENG 2204'],
  'ENG 4202': ['ENG 2104'],
  'ENG 4203': ['ENG 2104'],
  'ENG 4206': ['ENG 2104'],
  'ENG 4101': ['ENG 2104'],
  'ENG 4105': ['ENG 3204'],
  'ENG 4106': ['ENG 3204'],
  'ENG 4209': ['ENG 3204'],
  'ENG 4211': ['ENG 3204'],
  'ENG 4210': ['ENG 3102'],
  'ENG 4207': ['ENG 3204'],
  'ENG 4107': ['ENG 3204'],
  'ENG 4208': ['ENG 3204'],
  'ENG 4201B': ['ENG 4201A'],
};

/// The oldest first.
final englishCurricula = [
  Curriculum(
    123,
    [
      const CourseGroup('General education', 21, [
        'ENG 1011', 'BDS 1202', 'ENG 1013', 'CSE 1105', 'GED 2103',
        'GED 3101', //
        'GED 3202',
      ]),
      const CourseGroup(
          'Bangla or entrepreneurship', 3, ['GED 2005', 'GED 4003'],
          choose: 1),
      const CourseGroup('Core', 57, [
        'ENG 1102', 'ENG 1103', 'ENG 1202', 'ENG 1203', 'ENG 1205',
        'ENG 2101', //
        'ENG 2201', 'ENG 2102', 'ENG 2103', 'ENG 2205', 'ENG 2202', 'ENG 2203',
        'ENG 3101', 'ENG 3201', 'ENG 3203', 'ENG 3102', 'ENG 3202', 'ENG 3104',
        'ENG 3204',
      ]),
      const CourseGroup('Literature, optional', 3, ['ENG 2104', 'ENG 2105'],
          choose: 1),
      const CourseGroup(
          'Style or acquisition, optional', 3, ['ENG 2204', 'ENG 2206'],
          choose: 1),
      const CourseGroup(
          'Grammar or media, optional', 3, ['ENG 3103', 'ENG 3105'],
          choose: 1),
      const CourseGroup(
          'Theory or writing, optional', 3, ['ENG 3205', 'ENG 3206'],
          choose: 1),
      const CourseGroup(
          'Electives',
          27,
          [
            'ENG 4102', 'ENG 4103', 'ENG 4205', 'ENG 4202', 'ENG 4203',
            'ENG 4206', //
            'ENG 4101', 'ENG 4105', 'ENG 4106', 'ENG 4209', 'ENG 4211',
            'ENG 4210',
            'ENG 4207', 'ENG 4107', 'ENG 4108', 'ENG 4208',
          ],
          choose: 9),
      const CourseGroup('Thesis', 3, ['ENG 4201A', 'ENG 4201B'],
          isProject: true),
    ],
    const [
      Major(
          'Literature',
          9,
          [
            'ENG 4102', 'ENG 4103', 'ENG 4205', 'ENG 4202', 'ENG 4203',
            'ENG 4206', //
            'ENG 4101', 'ENG 4105', 'ENG 4106',
          ],
          required: 9),
      Major(
          'English Language Teaching',
          9,
          [
            'ENG 4209', 'ENG 4211', 'ENG 4210', 'ENG 4207', 'ENG 4107',
            'ENG 4108', //
            'ENG 4105', 'ENG 4208', 'ENG 4106',
          ],
          required: 9),
    ],
    label: 'Now on UIU’s website',
    prerequisites: Prerequisites(_needs),
    majorRule:
        'You choose one of the two majors and take all nine courses of it.',
  ),
];
