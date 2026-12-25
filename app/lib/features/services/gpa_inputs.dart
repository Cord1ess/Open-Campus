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
      width: 140,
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
          DropdownMenuItem(value: null, child: Text('— $hint —')),
          for (final g in uiuGrades)
            DropdownMenuItem(
              value: g.point,
              child: Text('${g.letter}  (${g.point.toStringAsFixed(2)})'),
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
    return FormWidth(
      maxWidth: 560,
      child: Row(children: [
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
      ]),
    );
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
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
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
          ],
        ),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              courses.add(PlannedCourse(
                  label: 'Course ${courses.length + 1}',
                  credit: 3,
                  gradePoint: newCourseGrade));
              onChanged();
            },
            icon: const Icon(AppIcons.add, size: 18),
            label: const Text('Add course'),
          ),
        ),
      ],
    );
  }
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
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg, vertical: Spacing.sm),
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
          if (onRemove != null) ...[
            const SizedBox(width: Spacing.xs),
            IconButton(
              icon: const Icon(AppIcons.clear, size: 18),
              tooltip: 'Remove course',
              onPressed: onRemove,
            ),
          ],
        ],
      ),
    );
  }
}

/// A compact −/+ stepper for a course's credit hours (0–6).
class _CreditStepper extends StatelessWidget {
  final double credit;
  final ValueChanged<double> onChanged;
  const _CreditStepper({required this.credit, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    Widget btn(IconData icon, String tip, VoidCallback onTap) => IconButton(
          icon: Icon(icon, size: 18),
          tooltip: tip,
          onPressed: onTap,
          style: IconButton.styleFrom(
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
        );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(AppIcons.remove, 'Fewer credits',
              () => onChanged((credit - 1).clamp(0, 6).toDouble())),
          SizedBox(
            width: 40,
            child: Text('${credit.toStringAsFixed(0)} cr',
                textAlign: TextAlign.center,
                style: context.text.labelLarge
                    ?.copyWith(fontFeatures: tabularFigures)),
          ),
          btn(AppIcons.add, 'More credits',
              () => onChanged((credit + 1).clamp(0, 6).toDouble())),
        ],
      ),
    );
  }
}
