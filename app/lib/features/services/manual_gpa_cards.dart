import 'package:flutter/material.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'gpa_inputs.dart';
import 'numeric_input.dart';

/// Projects a new CGPA from hand-typed standing and expected grades.
class ManualCgpaCard extends StatefulWidget {
  const ManualCgpaCard({super.key});

  @override
  State<ManualCgpaCard> createState() => _ManualCgpaCardState();
}

class _ManualCgpaCardState extends State<ManualCgpaCard> {
  final _completed = TextEditingController();
  final _currentCgpa = TextEditingController();
  final List<PlannedCourse> _courses = [
    PlannedCourse(label: 'Course 1', credit: 3, gradePoint: 4.0),
  ];

  @override
  void dispose() {
    _completed.dispose();
    _currentCgpa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Clamp inputs to valid ranges before they reach the projection math.
    final completed = clampNonNeg(_completed.text);
    final currentCgpa = clampCgpa(_currentCgpa.text);

    // GPA and its credit base come from ONE computation so they can't diverge.
    final trim = weightedGpaWithCredits(
        _courses.map((c) => (credit: c.credit, point: c.gradePoint)));
    final trimGpa = trim.gpa;
    final trimCredits = trim.credits;
    final canProject =
        completed != null && currentCgpa != null && trimGpa != null;
    final newCgpa = canProject
        ? projectedCgpa(
            currentCgpa: currentCgpa,
            completedCredits: completed,
            trimesterGpa: trimGpa,
            trimesterCredits: trimCredits,
          )
        : null;

    return Section(
      title: 'CGPA calculator',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StandingFields(
            cgpa: _currentCgpa,
            completed: _completed,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: Spacing.lg),
          Text('This trimester’s courses', style: context.text.titleSmall),
          const SizedBox(height: Spacing.sm),
          CourseListEditor(
            courses: _courses,
            onChanged: () => setState(() {}),
            newCourseGrade: 4.0,
          ),
          const SizedBox(height: Spacing.lg),
          StatStrip(bordered: false, items: [
            StatBlock(
                label: 'Trimester GPA',
                value: trimGpa?.toStringAsFixed(2) ?? '—'),
            StatBlock(
                label: 'Projected CGPA',
                value: newCgpa?.toStringAsFixed(2) ?? '—',
                valueColor: newCgpa != null ? context.palette.accentInk : null),
          ]),
          if (!canProject)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.sm),
              child: Text(
                  'Enter your current CGPA, completed credits, and grades to '
                  'project your new CGPA.',
                  style: context.text.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// What a trimester's GPA would be, without any current standing.
class PlannerCard extends StatefulWidget {
  const PlannerCard({super.key});

  @override
  State<PlannerCard> createState() => _PlannerCardState();
}

class _PlannerCardState extends State<PlannerCard> {
  final List<PlannedCourse> _courses = [
    PlannedCourse(label: 'Course 1', credit: 3),
    PlannedCourse(label: 'Course 2', credit: 3),
    PlannedCourse(label: 'Course 3', credit: 3),
  ];

  @override
  Widget build(BuildContext context) {
    final gpa = weightedGpa(
        _courses.map((c) => (credit: c.credit, point: c.gradePoint)));
    return Section(
      title: 'Trimester planner',
      trailing: StatusBadge(
        gpa == null ? 'GPA —' : 'GPA ${gpa.toStringAsFixed(2)}',
        tone: gpa == null ? StatusTone.neutral : StatusTone.accent,
      ),
      child: CourseListEditor(
        courses: _courses,
        onChanged: () => setState(() {}),
      ),
    );
  }
}

/// The UIU letter-grade scale for reference.
class GradeChartCard extends StatelessWidget {
  const GradeChartCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Section(
      title: 'UIU grade scale',
      child: SimpleTable(
        columns: const ['Grade', 'Point', 'Marks', 'Assessment'],
        numeric: const [false, true, false, false],
        rows: [
          for (final g in uiuGrades)
            [
              g.letter,
              g.point.toStringAsFixed(2),
              '${g.minMark}–${g.maxMark}',
              g.assessment,
            ],
        ],
      ),
    );
  }
}
