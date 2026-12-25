import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'gpa_inputs.dart';
import 'numeric_input.dart';
import 'target_planner.dart';

/// What the grades of a trimester do to the CGPA, and what a goal takes: for the
/// student's own courses, or for any numbers.
class GpaPage extends StatefulWidget {
  const GpaPage({super.key});

  @override
  State<GpaPage> createState() => _GpaPageState();
}

class _GpaPageState extends State<GpaPage> {
  bool _own = true;

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'GPA planner',
        tabs: SegmentedControl<bool>(
          value: _own,
          onChanged: (v) => setState(() => _own = v),
          options: const [
            SegmentOption(true, 'My courses'),
            SegmentOption(false, 'Any numbers'),
          ],
        ),
        body: _own
            ? ResourceView(
                provider: courseHistoryProvider,
                loadingLabel: 'Loading your courses…',
                errorTitle: 'Couldn’t load your courses',
                builder: _OwnCourses.new,
              )
            : const _AnyNumbers(),
      );
}

class _OwnCourses extends ConsumerStatefulWidget {
  final CourseHistoryData history;
  const _OwnCourses(this.history);

  @override
  ConsumerState<_OwnCourses> createState() => _OwnCoursesState();
}

class _OwnCoursesState extends ConsumerState<_OwnCourses> {
  /// The grade expected in each running course, by its place in the list, as a
  /// code can be blank or occur twice.
  final _expected = <int, double?>{};

  @override
  Widget build(BuildContext context) {
    final cgpa = widget.history.cgpa;
    final completed = widget.history.completedCredits;
    if (cgpa == null || completed == null) {
      return const EmptyState(
        icon: AppIcons.results,
        title: 'No CGPA yet',
        message:
            'It appears after your first graded trimester. Until then, try '
            'it out with any numbers.',
      );
    }
    // The CGPA stays hidden here too until it's revealed.
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final running = [
      for (final c in widget.history.courses)
        if (c.isRunning) c
    ];
    double? grade(int i) =>
        _expected.containsKey(i) ? _expected[i] : maxGradePoint;
    final term = weightedGpaWithCredits([
      for (final (i, c) in running.indexed)
        if (c.credit case final credit?) (credit: credit, point: grade(i)),
    ]);
    final left = running.where((c) => c.credit == null).length;

    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: Reveal(
        child: _Outcome(
          term: term.gpa,
          cgpa: projectedCgpa(
            currentCgpa: cgpa,
            completedCredits: completed,
            trimesterGpa: term.gpa ?? 0,
            trimesterCredits: term.gpa == null ? 0 : term.credits,
          ),
          before: cgpa,
          secret: true,
        ),
      ),
      main: Stacked(
        children: [
          if (running.isNotEmpty)
            Reveal(
              index: 1,
              child: RowGroup(
                title: 'Grades you expect',
                children: [
                  for (final (i, c) in running.indexed)
                    RowFrame(
                      trailing: GradeDropdown(
                        value: grade(i),
                        onChanged: (v) => setState(() => _expected[i] = v),
                      ),
                      child: CourseName(
                        code: c.courseCode ?? c.courseName ?? 'Course',
                        title: c.courseName,
                        extra: c.credit == null
                            ? null
                            : '${c.credit!.toStringAsFixed(0)} cr',
                      ),
                    ),
                ],
              ),
            ),
          if (left > 0)
            Text(
                left == 1
                    ? 'One course doesn’t count here: UCAM doesn’t give its '
                        'credits.'
                    : '$left courses don’t count here: UCAM doesn’t give their '
                        'credits.',
                style: context.text.bodySmall),
          Reveal(
            index: 2,
            child: TargetPlannerCard(
              currentCgpa: cgpa,
              completedCredits: completed,
              cgpaShown: shown,
            ),
          ),
          const Reveal(index: 3, child: _GradeScale()),
        ],
      ),
    );
  }
}

class _AnyNumbers extends StatefulWidget {
  const _AnyNumbers();

  @override
  State<_AnyNumbers> createState() => _AnyNumbersState();
}

class _AnyNumbersState extends State<_AnyNumbers> {
  final _cgpa = TextEditingController();
  final _completed = TextEditingController();
  final _courses = [
    for (var i = 1; i <= 3; i++)
      PlannedCourse(label: 'Course $i', credit: 3, gradePoint: maxGradePoint),
  ];

  @override
  void dispose() {
    _cgpa.dispose();
    _completed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void changed() => setState(() {});
    final cgpa = clampCgpa(_cgpa.text);
    final completed = clampNonNeg(_completed.text);
    final term = weightedGpaWithCredits(
        [for (final c in _courses) (credit: c.credit, point: c.gradePoint)]);
    final known = cgpa != null && completed != null;

    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: _Outcome(
        term: term.gpa,
        before: cgpa,
        cgpa: known && term.gpa != null
            ? projectedCgpa(
                currentCgpa: cgpa,
                completedCredits: completed,
                trimesterGpa: term.gpa!,
                trimesterCredits: term.credits,
              )
            : null,
      ),
      main: Stacked(
        children: [
          Section(
            title: 'Where you are',
            child: StandingFields(
                cgpa: _cgpa, completed: _completed, onChanged: changed),
          ),
          Section(
            title: 'The trimester',
            child: CourseListEditor(
              courses: _courses,
              onChanged: changed,
              newCourseGrade: maxGradePoint,
            ),
          ),
          if (known)
            TargetPlannerCard(
              // A slider that starts at the CGPA follows a new one.
              key: ValueKey(cgpa),
              currentCgpa: cgpa,
              completedCredits: completed,
              cgpaShown: true,
            ),
          const _GradeScale(),
        ],
      ),
    );
  }
}

/// What the page is about: the trimester's GPA and the CGPA after it.
class _Outcome extends StatelessWidget {
  final double? term;
  final double? cgpa;
  final double? before;

  /// Hides what would tell the student's own CGPA.
  final bool secret;
  const _Outcome({
    required this.term,
    required this.cgpa,
    required this.before,
    this.secret = false,
  });

  @override
  Widget build(BuildContext context) {
    return Panel(
      colors: context.palette.tone(StatusTone.accent),
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatBlock(
            label: 'CGPA after this trimester',
            value: cgpa?.toStringAsFixed(2) ?? '—',
            large: true,
            secretId: secret ? Secrets.cgpa : null,
          ),
          const SizedBox(height: Spacing.lg),
          Row(
            children: [
              Expanded(
                child: StatBlock(
                  label: 'Trimester GPA',
                  value: term?.toStringAsFixed(2) ?? '—',
                ),
              ),
              Expanded(
                child: StatBlock(
                  label: 'CGPA now',
                  value: before?.toStringAsFixed(2) ?? '—',
                  secretId: secret ? Secrets.cgpa : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// UIU's letters, points and marks.
class _GradeScale extends StatelessWidget {
  const _GradeScale();

  @override
  Widget build(BuildContext context) => RowGroup(
        children: [
          ExpandRow(
            title: 'UIU grade scale',
            subtitle: 'Marks and points of each letter',
            child: Column(
              children: [
                for (final g in uiuGrades)
                  KeyValueRow(
                    label: '${g.letter} · ${g.minMark}–${g.maxMark} marks',
                    value: g.point.toStringAsFixed(2),
                  ),
              ],
            ),
          ),
        ],
      );
}
