import 'prerequisites.dart';

export 'curricula/titles.dart';

/// Courses that belong together, and how many of them it takes.
class CourseGroup {
  final String name;
  final double credits;
  final List<String> courses;

  /// Any so many of [courses]. Null for all of them.
  final int? choose;

  /// The final project, thesis or internship, which no waiver covers.
  final bool isProject;
  const CourseGroup(this.name, this.credits, this.courses,
      {this.choose, this.isProject = false});
}

/// Elective courses of one area.
class Major {
  final String name;

  /// How many of them make it a major.
  final int needs;
  final List<String> courses;

  /// How many of [needs] have to be the first ones of [courses].
  final int required;
  const Major(this.name, this.needs, this.courses, {this.required = 0});
}

/// The group that has the courses of the majors.
const electiveGroup = 'Electives';

/// What a degree is made of.
class Curriculum {
  final double credits;
  final List<CourseGroup> groups;
  final List<Major> majors;

  /// Those of a newer curriculum, which older students can choose too.
  final List<Major> newerMajors;

  /// The first admission trimester (termCode) it is for. Null if not known.
  final int? from;

  /// Tells it from the others of its programme.
  final String label;
  final Prerequisites prerequisites;

  /// What the programme asks for about majors.
  final String? majorRule;
  const Curriculum(this.credits, this.groups, this.majors,
      {this.newerMajors = const [],
      this.from,
      required this.label,
      required this.prerequisites,
      this.majorRule});
}
