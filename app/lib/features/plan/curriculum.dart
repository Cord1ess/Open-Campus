// What a CSE degree is made of, from the three curricula UIU's CSE department has
// published: with 137 credits, with 138, and the one of March 2026 with 141, "for
// the students of Summer 2026 and onwards". Older students "can take the new
// courses and also do their majors from the new majors".

/// Courses that belong together, and how many of them it takes.
class CourseGroup {
  final String name;
  final double credits;
  final List<String> courses;

  /// Any so many of [courses]. Null for all of them.
  final int? choose;
  const CourseGroup(this.name, this.credits, this.courses, {this.choose});
}

/// Elective courses of one area.
class Major {
  final String name;

  /// How many of them make it a specialization.
  final int needs;
  final List<String> courses;
  const Major(this.name, this.needs, this.courses);
}

class Curriculum {
  final int credits;
  final List<CourseGroup> groups;
  final List<Major> majors;

  /// Those of the newer curriculum, which older students can choose too.
  final List<Major> newerMajors;
  const Curriculum(this.credits, this.groups, this.majors,
      {this.newerMajors = const []});

  /// The published one with so many credits.
  static Curriculum? withCredits(double? credits) =>
      curricula.where((c) => c.credits == credits?.round()).firstOrNull;

  /// The one for students admitted in [term] (termCode), as far as is known.
  static Curriculum admittedIn(int? term) =>
      (term ?? 0) >= 262 ? curricula.last : curricula[1];
}

const electiveGroup = 'Electives', projectGroup = 'Final year project';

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
const _project =
    CourseGroup(projectGroup, 6, ['CSE 4000A', 'CSE 4000B', 'CSE 4000C']);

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

/// By their credits, the newest last.
final curricula = <Curriculum>[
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

const curriculumTitles = {
  'ENG 1011': 'English I',
  'ENG 1013': 'English II',
  'SOC 2101': 'Society, Environment and Engineering Ethics',
  'PMG 4101': 'Project Management',
  'BDS 1201': 'History of the Emergence of Bangladesh',
  'ECO 4101': 'Economics',
  'SOC 4101': 'Introduction to Sociology',
  'ACT 2111': 'Financial and Managerial Accounting',
  'IPE 3401': 'Industrial and Operational Management',
  'TEC 2499': 'Technology Entrepreneurship',
  'GED 4003': 'Technology Entrepreneurship',
  'PSY 2101': 'Psychology',
  'BDS 2201': 'Bangladesh Studies',
  'BAN 2501': 'Bangla',
  'SOC 4301': 'Introduction to Anthropology',
  'FLN 1101': 'Introduction to a Foreign Language',
  'SWL 4101': 'Software and Law',
  'BHV 2101': 'Introduction to Behavioral Science',
  'MKT 4313': 'Digital Marketing',
  'URC 1101': 'Life Skill for Success',
  'URC 1103': 'Life Skills for Success',
  'PHY 2105': 'Physics',
  'PHY 2106': 'Physics Laboratory',
  'BIO 3105': 'Biology for Engineers',
  'MATH 1151': 'Fundamental Calculus',
  'MATH 2183': 'Calculus and Linear Algebra',
  'MATH 2201': 'Coordinate Geometry and Vector Analysis',
  'MATH 2205': 'Probability and Statistics',
  'EEE 2113': 'Electrical Circuits',
  'EEE 2123': 'Electronics',
  'EEE 2124': 'Electronics Laboratory',
  'EEE 4261': 'Green Computing',
  'CSE 1110': 'Introduction to Computer Systems',
  'CSE 1111': 'Structured Programming Language',
  'CSE 1112': 'Structured Programming Language Laboratory',
  'CSE 1115': 'Object Oriented Programming',
  'CSE 1116': 'Object Oriented Programming Laboratory',
  'CSE 2118': 'Advanced Object Oriented Programming Laboratory',
  'CSE 4165': 'Web Programming',
  'CSE 4181': 'Mobile Application Development',
  'CSE 1325': 'Digital Logic Design',
  'CSE 1326': 'Digital Logic Design Laboratory',
  'CSE 3313': 'Computer Architecture',
  'CSE 4325': 'Microprocessors and Microcontrollers',
  'CSE 4326': 'Microprocessors and Microcontrollers Laboratory',
  'CSE 2213': 'Discrete Mathematics',
  'CSE 2215': 'Data Structure and Algorithms I',
  'CSE 2216': 'Data Structure and Algorithms I Laboratory',
  'CSE 2217': 'Data Structure and Algorithms II',
  'CSE 2218': 'Data Structure and Algorithms II Laboratory',
  'CSE 2233': 'Theory of Computation',
  'CSE 3411': 'System Analysis and Design',
  'CSE 3412': 'System Analysis and Design Laboratory',
  'CSE 3421': 'Software Engineering',
  'CSE 3422': 'Software Engineering Laboratory',
  'CSE 4531': 'Computer Security',
  'CSE 3521': 'Database Management Systems',
  'CSE 3522': 'Database Management Systems Laboratory',
  'CSE 4509': 'Operating Systems',
  'CSE 4510': 'Operating Systems Laboratory',
  'CSE 3711': 'Computer Networks',
  'CSE 3712': 'Computer Networks Laboratory',
  'CSE 3811': 'Artificial Intelligence',
  'CSE 3812': 'Artificial Intelligence Laboratory',
  'CSE 4889': 'Machine Learning',
  'CSE 4000A': 'Final Year Design Project - I',
  'CSE 4000B': 'Final Year Design Project - II',
  'CSE 4000C': 'Final Year Design Project - III',
  'CSE 3542': 'Industry Internship',
  'CSE 3715': 'Data Communication',
  'CSE 4121': 'Security Monitoring',
  'CSE 4123': 'Software and Application Security',
  'CSE 4125': 'Ethical Hacking and Network Defense',
  'CSE 4127': 'Cloud Security',
  'CSE 4129': 'Digital Forensics',
  'CSE 4131': 'Internet of Things (IoT) Security',
  'CSE 4133': 'Business Intelligence',
  'CSE 4199': 'Special Topics on Network and Cyber Security',
  'CSE 4299': 'Special Topics on Software Engineering',
  'CSE 4327': 'VLSI Design',
  'CSE 4329': 'Digital System Design',
  'CSE 4337': 'Robotics',
  'CSE 4379': 'Real-time Embedded Systems',
  'CSE 4397': 'Interfacing',
  'CSE 4399': 'Special Topics on Embedded System and Robotics',
  'CSE 4413': 'Virtual Reality/Augmented Reality System Design',
  'CSE 4435': 'Software Architecture',
  'CSE 4451': 'Human Computer Interaction',
  'CSE 4485': 'Game Design and Development',
  'CSE 4495': 'Software Testing and Quality Assurance',
  'CSE 4499': 'Special Topics on Business System Engineering',
  'CSE 4519': 'Distributed Systems',
  'CSE 4523': 'Simulation and Modeling',
  'CSE 4547': 'Multimedia Systems Design',
  'CSE 4567': 'Advanced Database Management Systems',
  'CSE 4587': 'Cloud Computing',
  'CSE 4599': 'Special Topics on AI and Data Science',
  'CSE 4601': 'Mathematical Analysis for Computer Science',
  'CSE 4611': 'Compiler Design',
  'CSE 4613': 'Computational Geometry',
  'CSE 4621': 'Computer Graphics',
  'CSE 4633': 'Basic Graph Theory',
  'CSE 4655': 'Algorithm Engineering',
  'CSE 4759': 'Wireless and Cellular Communication',
  'CSE 4763': 'Electronic Business',
  'CSE 4765': 'Electronic Commerce',
  'CSE 4777': 'Network Security',
  'CSE 4783': 'Cryptography',
  'CSE 4793': 'Advanced Network Services and Management',
  'CSE 4811': 'Natural Language Processing',
  'CSE 4813': 'Deep Learning',
  'CSE 4815': 'Large Language Model and Generative AI',
  'CSE 4817': 'Big Data Analytics',
  'CSE 4819': 'AI for Autonomous Systems',
  'CSE 4821': 'Digital Marketing',
  'CSE 4823': 'Data Driven Decision Making',
  'CSE 4825': 'Speech Processing and Recognition',
  'CSE 4853': 'Internet of Things (IoT)',
  'CSE 4871': 'Data Analytics',
  'CSE 4883': 'Digital Image Processing',
  'CSE 4891': 'Data Mining',
  'CSE 4893': 'Introduction to Bioinformatics',
  'CSE 4941': 'Enterprise Systems: Concepts and Practice',
  'CSE 4943': 'Web Application Security',
  'CSE 4945': 'UI: Concepts and Design',
  'CSE 4949': 'IT Audit: Concepts and Practice',
};

/// Null for electives, whose credits differ between the curricula.
double? curriculumCredits(String course) => switch (course) {
      'BDS 1201' || 'URC 1103' => 2,
      'CSE 4000A' || 'CSE 4000B' || 'CSE 4000C' => 2,
      'CSE 1110' => 1,
      _ when (curriculumTitles[course] ?? '').endsWith('Laboratory') => 1,
      _ when _electives.contains(course) => null,
      _ => 3,
    };

final _electives = {
  for (final m in _majors2026.followedBy(_olderMajors)) ...m.courses,
}..removeAll(const ['CSE 4165', 'CSE 4181', 'CSE 4889']);
