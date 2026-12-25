import 'package:flutter/material.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'numeric_input.dart';

/// A compact UIU-grade dropdown used across the GPA tool.
class GradeDropdown extends StatelessWidget {
  final double? value;
  final ValueChanged<double?> onChanged;
  final String hint;
  const GradeDropdown({
    super.key,
    required this.value,
    required this.onChanged,
    this.hint = 'Grade',
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 124,
      child: DropdownButtonFormField<double?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
              horizontal: Spacing.md, vertical: Spacing.sm),
          hintText: hint,
        ),
        items: [
          DropdownMenuItem(value: null, child: Text(hint)),
          for (final g in uiuGrades)
            DropdownMenuItem(
              value: g.point,
              child: Text('${g.letter}  ${g.point.toStringAsFixed(2)}'),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Two side-by-side numeric fields (current CGPA + completed credits).
class StandingFields extends StatelessWidget {
  final TextEditingController cgpa;
  final TextEditingController completed;
  final VoidCallback onChanged;
  const StandingFields(
      {super.key,
      required this.cgpa,
      required this.completed,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: TextField(
          controller: cgpa,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: decimalInput,
          onChanged: (_) => onChanged(),
          decoration: const InputDecoration(labelText: 'Current CGPA'),
        ),
      ),
      const SizedBox(width: Spacing.md),
      Expanded(
        child: TextField(
          controller: completed,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: decimalInput,
          onChanged: (_) => onChanged(),
          decoration: const InputDecoration(labelText: 'Completed credits'),
        ),
      ),
    ]);
  }
}

/// The editable courses of a planned trimester, with a button to add one.
/// Edits [courses] in place and reports each change.
class CourseListEditor extends StatelessWidget {
  final List<PlannedCourse> courses;
  final VoidCallback onChanged;

  /// Grade a newly added course starts with.
  final double? newCourseGrade;
  const CourseListEditor({
    super.key,
    required this.courses,
    required this.onChanged,
    this.newCourseGrade,
  });

  @override
  Widget build(BuildContext context) => RowGroup(
        children: [
          for (final c in courses)
            _CourseInputRow(
              key: ObjectKey(c),
              course: c,
              onChanged: onChanged,
              onRemove: courses.length > 1
                  ? () {
                      courses.remove(c);
                      onChanged();
                    }
                  : null,
            ),
          ListRow(
            icon: AppIcons.add,
            title: 'Add course',
            chevron: false,
            onTap: () {
              courses.add(PlannedCourse(
                  label: 'Course ${courses.length + 1}',
                  credit: 3,
                  gradePoint: newCourseGrade));
              onChanged();
            },
          ),
        ],
      );
}

/// One editable course line: credit stepper, grade dropdown, remove.
class _CourseInputRow extends StatelessWidget {
  final PlannedCourse course;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  const _CourseInputRow(
      {super.key,
      required this.course,
      required this.onChanged,
      this.onRemove});

  @override
  Widget build(BuildContext context) => GroupItem(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm, vertical: Spacing.sm),
          child: Row(
            children: [
              _CreditStepper(
                credit: course.credit,
                onChanged: (c) {
                  course.credit = c;
                  onChanged();
                },
              ),
              const Spacer(),
              GradeDropdown(
                value: course.gradePoint,
                onChanged: (v) {
                  course.gradePoint = v;
                  onChanged();
                },
              ),
              if (onRemove != null)
                IconButton(
                  icon: const Icon(AppIcons.clear, size: 18),
                  tooltip: 'Remove course',
                  onPressed: onRemove,
                )
              else
                const SizedBox(width: Spacing.sm),
            ],
          ),
        ),
      );
}

/// A course's credit hours (0–6) with a button on either side.
class _CreditStepper extends StatelessWidget {
  final double credit;
  final ValueChanged<double> onChanged;
  const _CreditStepper({required this.credit, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(AppIcons.remove, size: 18),
            tooltip: 'Fewer credits',
            onPressed:
                credit > 0 ? () => onChanged((credit - 1).clamp(0, 6)) : null,
          ),
          Text('${credit.toStringAsFixed(0)} cr',
              style: context.text.titleSmall
                  ?.copyWith(fontFeatures: tabularFigures)),
          IconButton(
            icon: const Icon(AppIcons.add, size: 18),
            tooltip: 'More credits',
            onPressed:
                credit < 6 ? () => onChanged((credit + 1).clamp(0, 6)) : null,
          ),
        ],
      );
}
