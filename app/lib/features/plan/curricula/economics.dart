// Economics, from the curricula on the website of UIU's business school.

import '../curriculum.dart';
import '../prerequisites.dart';

const _majorRule =
    'Five courses of one area make a major, and you need no major to graduate. '
    'At least four of the nine have to be ECO courses.';

const _core2026 = CourseGroup('Core', 57, [
  'ECO 1301', 'ECO 1302', 'ECO 1376', 'ECO 2307', 'ECO 2316', 'ECO 2319', //
  'FIN 2319', 'ECO 2365', 'ECO 3305', 'ECO 3306', 'ECO 3310', 'ECO 3313',
  'ECO 3325', 'ECO 3350', 'ECO 3361', 'ECO 3373', 'ECO 3374', 'ECO 4350',
  'ECO 4390',
]);
const _core = CourseGroup('Core', 57, [
  'ECO 2303', 'ECO 1301', 'ECO 1302', 'ECO 1374', 'ECO 2314', 'ECO 2315', //
  'ECO 2365', 'ECO 3301', 'ECO 3302', 'ECO 3310', 'ECO 3311', 'ECO 3326',
  'ECO 3327', 'ECO 3350', 'ECO 3361', 'ECO 3370', 'ECO 3371', 'ECO 4350',
  'ECO 4390',
]);
const _electives = CourseGroup(
    'Electives',
    27,
    [
      'ECO 3340', 'ECO 3342', 'ECO 4155', 'ECO 4338', 'ECO 4349', 'ECO 4375', //
      'ECO 4380', 'ECO 4386', 'ECO 4351', 'ECO 4392', 'ECO 4391', 'ECO 3329',
      'ECO 4345', 'ECO 4360', 'ECO 3337', 'ECO 3339', 'ECO 4123', 'ECO 4353',
      'ECO 3331', 'ECO 4371', 'ECO 3330', 'ECO 3349', 'ECO 3353', 'ECO 4320',
      'ECO 4329', 'ECO 4319', 'ECO 4344', 'ECO 4348', 'FIN 3123', 'FIN 4219',
      'FIN 3337', 'FIN 4321', 'IBS 3121', 'MGT 3224', 'MGT 3341', 'MGT 3229',
      'MKT 4102', 'MKT 4309', 'ECO 3335', 'ECO 4387', 'ECO 3383', 'ECO 4388',
      'ECO 3351', 'ECO 4379', 'FIN 4117', 'ECO 4346', 'ECO 4356', 'ECO 4357',
      'ECO 4358', 'ECO 4359',
    ],
    choose: 9);
const _internshipOrResearch =
    CourseGroup('Internship or research', 3, ['ECO 4394'], isProject: true);

const _needs = {
  'ECO 1335': ['ECO 1304'],
  'BUS 2112': ['ENG 1013'],
  'ENG 1013': ['ENG 1011'],
  'BDS 1201': ['ENG 1011'],
  'ECO 3362': ['ECO 2316', 'ECO 2319'],
  'ACN 1309': ['ACN 1205'],
  'ECN 3230': ['ECO 1301'],
  'MGT 1307': ['ENG 1013'],
  'MKT 2320': ['ECO 1301'],
  'SOC 1105': ['ENG 1013'],
  'ECO 2313': ['ECO 1301'],
  'FIN 4332': ['ECO 2307', 'ECO 1376'],
  'ECO 1302': ['ECO 1301'],
  'ECO 1376': ['ECO 1335'],
  'ECO 2307': ['ECO 1304'],
  'ECO 2316': ['ECO 1301', 'ECO 1304'],
  'ECO 2319': ['ECO 1302'],
  'FIN 2319': ['BUS 1102', 'ACN 1205'],
  'ECO 2365': ['ECO 2316', 'ECO 1335'],
  'ECO 3305': ['ECO 2307', 'ECO 2316'],
  'ECO 3306': ['ECO 2307', 'ECO 2319'],
  'ECO 3310': ['ECO 2319'],
  'ECO 3313': ['ECO 2316'],
  'ECO 3325': ['ECO 2316', 'ECO 2319'],
  'ECO 3350': ['ECO 2316', 'ECO 2319'],
  'ECO 3361': ['ECO 2316'],
  'ECO 3373': ['ECO 1376'],
  'ECO 3374': ['ECO 3373'],
  'ECO 4350': ['ECO 3305'],
  'ECO 4390': ['ECO 1376', 'ECO 3374'],
  'ECO 3103': ['ECO 1302'],
  'ECO 3318': ['ECO 1301'],
  'ECO 3331': ['ECO 2316'],
  'ECO 3332': ['ECO 1302'],
  'ECO 3333': ['ECO 1302'],
  'ECO 4338': ['ECO 2319'],
  'ECO 4340': ['ECO 1301', 'ECO 1302'],
  'ECO 4341': ['ECO 1302', 'ECO 3350'],
  'ECO 4345': ['ECO 2316', 'ECO 3310', 'ECO 3350'],
  'ECO 4347': ['ECO 3306', 'ECO 3310'],
  'ECO 4351': ['ECO 2316'],
  'ECO 4352': ['ECO 3374'],
  'ECO 4353': ['ECO 3305'],
  'ECO 4360': ['ECO 2316'],
  'ECO 4370': ['ECO 3350', 'ECO 3374'],
  'ECO 4373': ['ECO 3306'],
  'ECO 4375': ['ECO 1302', 'ECO 2319'],
  'ECO 4376': ['ECO 3313'],
  'ECO 4380': ['ECO 2316', 'ECO 2319'],
  'ECO 4386': ['ECO 3305'],
  'ECO 4391': ['ECO 3305', 'ECO 3306'],
  'ECO 4392': ['ECO 2316'],
  'ECO 4399': ['ECO 1301', 'ECO 1302'],
};

final _needs2023 = {
  'ECO 1334': ['ECO 1303'],
  'BUS 2112': ['ENG 1013'],
  'ENG 1013': ['ENG 1011'],
  'ECO 3360': ['ECO 2314', 'ECO 2315'],
  'ACN 1309': ['ACN 1205'],
  'ECN 3230': ['ECO 1301'],
  'ENV 3227': ['ECO 1303'],
  'ENV 2308': ['ENG 1013'],
  'FIN 2319': ['ECO 1334', 'ACN 1205'],
  'HRM 4357': ['SOC 1105'],
  'ITR 2311': ['ENG 1013'],
  'MGT 1307': ['ENG 1013'],
  'MKT 2320': ['ECO 1301'],
  'PAM 1301': ['ENG 1013'],
  'SOC 1105': ['ENG 1013'],
  'SOC 2306': ['ENG 1013'],
  'ECO 2303': ['ECO 1303'],
  'ECO 1302': ['ECO 1301'],
  'ECO 1374': ['ECO 1334'],
  'ECO 2314': ['ECO 1301'],
  'ECO 2315': ['ECO 1302'],
  'ECO 2365': ['ECO 2314', 'ECO 1334'],
  'ECO 3301': ['ECO 2303', 'ECO 2314'],
  'ECO 3302': ['ECO 2303', 'ECO 2315'],
  'ECO 3310': ['ECO 2315'],
  'ECO 3311': ['ECO 2314'],
  'ECO 3326': ['ECO 2314', 'ECO 2315'],
  'ECO 3327': ['ECO 2315'],
  'ECO 3350': ['ECO 2303', 'ECO 2314', 'ECO 2315'],
  'ECO 3361': ['ECO 2314'],
  'ECO 3370': ['ECO 1374'],
  'ECO 3371': ['ECO 3370'],
  'ECO 4350': ['ECO 1301', 'ECO 1302'],
  'ECO 4390': ['ECO 1374', 'ECO 3371'],
  'ECO 3340': ['ECO 2314', 'ECO 2315'],
  'ECO 3342': ['ECO 2314'],
  'ECO 4155': ['ECO 2314', 'ECO 2315'],
  'ECO 4338': ['ECO 2315'],
  'ECO 4349': ['ECO 2314'],
  'ECO 4375': ['ECO 1301', 'ECO 1302'],
  'ECO 4380': ['ECO 1301', 'ECO 1302'],
  'ECO 4386': ['ECO 3301'],
  'ECO 4351': ['ECO 2314'],
  'ECO 4392': ['ECO 2314'],
  'ECO 4391': ['ECO 3301', 'ECO 3302'],
  'ECO 3329': ['ECO 3326'],
  'ECO 4345': ['ECO 2314', 'ECO 3310', 'ECO 3350'],
  'ECO 4360': ['ECO 2314', 'ECO 2315'],
  'ECO 3337': ['ECO 2303'],
  'ECO 3339': ['ECO 3337'],
  'ECO 4123': ['ECO 3302'],
  'ECO 4353': ['ECO 3301'],
  'ECO 3331': ['ECO 2314'],
  'ECO 4371': ['ECO 3371'],
  'ECO 3330': ['ECO 2303', 'ECO 1374'],
  'ECO 3349': ['ECO 3326'],
  'ECO 3353': ['ECO 1301', 'ECO 1302'],
  'ECO 4320': ['ECO 3326'],
  'ECO 4329': ['ECO 2315', 'ECO 3326'],
  'ECO 4319': ['ECO 3327'],
  'ECO 4344': ['ECO 3350', 'ECO 3371'],
  'ECO 4348': ['ECO 3350'],
  'FIN 3123': ['FIN 2319', 'ECO 1301', 'ACN 1205'],
  'FIN 4219': ['FIN 3123'],
  'FIN 3337': ['ECO 1302'],
  'IBS 3121': ['ECO 1302'],
  'MGT 3224': ['ECO 1303', 'ECO 1334'],
  'MGT 3341': ['MGT 3224'],
  'MGT 3229': ['ECO 1302', 'MGT 1307'],
  'ECO 3335': ['ECO 2314'],
  'ECO 4387': ['ECO 3371'],
  'ECO 3383': ['ECO 2303', 'ECO 2365'],
  'ECO 4388': ['ECO 2365', 'ECO 3335'],
  'ECO 3351': ['ECO 2314', 'ECO 2315', 'FIN 2319'],
  'ECO 4379': ['ECO 3371'],
  'FIN 4117': ['ECO 3301', 'ECO 1374', 'FIN 3123'],
  'ECO 4346': ['ECO 3351'],
  'ECO 4356': ['ECO 3351', 'ECO 3327'],
  'ECO 4357': ['ECO 3351', 'ECO 4349'],
  'ECO 4358': ['ECO 3351', 'ECO 4349'],
  'ECO 4359': ['ECO 3351', 'ECO 3327'],
};

/// The oldest first.
final economicsCurricula = [
  Curriculum(
    121,
    [
      const CourseGroup('General education', 28, [
        'URC 1103', 'BUS 1102', 'CST 1206', 'ECO 1303', 'ECO 1334',
        'BUS 2112', //
        'ENG 1011', 'ENG 1013', 'BDS 1201', 'ECO 3360',
      ]),
      const CourseGroup(
          'General education, optional',
          6,
          [
            'ACN 1205', 'ACN 1309', 'BNG 1102', 'MAT 1300', 'ECN 3230',
            'ENV 3227', //
            'ENV 2308', 'FIN 2319', 'HRM 4357', 'ITR 2311', 'MGT 1307',
            'MKT 2320',
            'PAM 1301', 'SOC 1105', 'SOC 2306',
          ],
          choose: 2),
      _core,
      _electives,
      _internshipOrResearch,
    ],
    const [
      Major('Quantitative Economics', 5, [
        'ECO 3337', 'ECO 3339', 'ECO 4123', 'ECO 4353', 'ECO 3331',
        'ECO 4371', //
        'ECO 3330',
      ]),
      Major('International Economics and Development', 5, [
        'ECO 3349', 'ECO 3353', 'ECO 4320', 'ECO 4329', 'ECO 4319',
        'ECO 4344', //
        'ECO 4348',
      ]),
      Major('Business Economics', 5, [
        'FIN 3123', 'FIN 4219', 'FIN 3337', 'FIN 4321', 'IBS 3121',
        'MGT 3224', //
        'MGT 3341', 'MGT 3229', 'MKT 4102', 'MKT 4309',
      ]),
      Major('Resource and Environment', 5, [
        'ECO 4386', 'ECO 3335', 'ECO 4387', 'ECO 3383', 'ECO 4388', //
      ]),
      Major('Financial Economics', 5, [
        'ECO 3351', 'ECO 4379', 'FIN 4117', 'ECO 4346', 'ECO 4356',
        'ECO 4357', //
        'FIN 4219', 'ECO 4358', 'ECO 4359',
      ]),
    ],
    from: 211,
    label: '2021–2022',
    prerequisites: Prerequisites({..._needs2023, 'ECO 4394': _core.courses}),
    majorRule: _majorRule,
  ),
  Curriculum(
    122,
    [
      const CourseGroup('General education', 26, [
        'BUS 1102', 'CST 1206', 'ECO 1303', 'ECO 1334', 'BUS 2112',
        'ENG 1011', //
        'ENG 1013', 'BDS 1201', 'ECO 3360',
      ]),
      const CourseGroup(
          'General education, optional',
          9,
          [
            'ACN 1205', 'ACN 1309', 'BNG 1102', 'MAT 1300', 'ECN 3230',
            'ENV 3227', //
            'ENV 2308', 'FIN 2319', 'HRM 4357', 'ITR 2311', 'MGT 1307',
            'MKT 2320',
            'PAM 1301', 'SOC 1105', 'SOC 2306', 'MIS 2220', 'URC 1101',
            'SOC 4301',
            'FLN 1101', 'SWL 4101', 'BHV 2101', 'MKT 4313', 'MKT 4319',
            'ACN 4351',
            'ACN 4350',
          ],
          choose: 3),
      _core,
      _electives,
      _internshipOrResearch,
    ],
    const [
      Major('Quantitative Economics', 5, [
        'ECO 3337', 'ECO 3339', 'ECO 4123', 'ECO 4353', 'ECO 3331',
        'ECO 4371', //
        'ECO 3330',
      ]),
      Major('International Economics and Development', 5, [
        'ECO 3349', 'ECO 3353', 'ECO 4320', 'ECO 4329', 'ECO 4319',
        'ECO 4344', //
        'ECO 4348',
      ]),
      Major('Business Economics', 5, [
        'FIN 3123', 'FIN 4219', 'FIN 3337', 'FIN 4321', 'IBS 3121',
        'MGT 3224', //
        'MGT 3341', 'MGT 3229', 'MKT 4102', 'MKT 4309',
      ]),
      Major('Resource and Environment', 5, [
        'ECO 4386', 'ECO 3335', 'ECO 4387', 'ECO 3383', 'ECO 4388', //
      ]),
      Major('Financial Economics', 5, [
        'ECO 3351', 'ECO 4379', 'FIN 4117', 'ECO 4346', 'ECO 4356',
        'ECO 4357', //
        'FIN 4219', 'ECO 4358', 'ECO 4359',
      ]),
    ],
    from: 231,
    label: '2023–2026',
    prerequisites: Prerequisites({..._needs2023, 'ECO 4394': _core.courses}),
    majorRule: _majorRule,
  ),
  Curriculum(
    122,
    [
      const CourseGroup('General education', 29, [
        'BUS 1102', 'ACN 1205', 'CST 1206', 'ECO 1304', 'ECO 1335',
        'BUS 2112', //
        'ENG 1011', 'ENG 1013', 'BDS 1201', 'ECO 3362',
      ]),
      const CourseGroup(
          'General education, optional',
          6,
          [
            'ACN 1309', 'ECN 3230', 'MGT 1307', 'MKT 2320', 'SOC 1105',
            'ECO 2313', //
            'FIN 4332', 'GED 4003',
          ],
          choose: 2),
      _core2026,
      const CourseGroup(
          'Open electives',
          27,
          [
            'ECO 3103', 'ECO 3318', 'ECO 3331', 'ECO 3332', 'ECO 3333',
            'ECO 4338', //
            'ECO 4340', 'ECO 4341', 'ECO 4345', 'ECO 4347', 'ECO 4351',
            'ECO 4352',
            'ECO 4353', 'ECO 4360', 'ECO 4370', 'ECO 4373', 'ECO 4375',
            'ECO 4376',
            'ECO 4380', 'ECO 4386', 'ECO 4391', 'ECO 4392', 'ECO 4399',
          ],
          choose: 9),
      const CourseGroup('Internship or research', 3, ['ECO 4396', 'ECO 4397'],
          choose: 1, isProject: true),
    ],
    const [],
    from: 263,
    label: 'Fall 2026 on',
    prerequisites: Prerequisites({
      ..._needs,
      'ECO 4396': _core2026.courses,
      'ECO 4397': _core2026.courses
    }),
  ),
];
