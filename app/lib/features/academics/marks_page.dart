import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import 'course_marks_page.dart';
import 'marks_model.dart';

/// Item-wise marks, opening on the latest trimester. Each course loads on its own
/// and fills in as its marks arrive. Each course shows a small marks table.
class MarksPage extends ConsumerStatefulWidget {
  const MarksPage({super.key});

  @override
  ConsumerState<MarksPage> createState() => _MarksPageState();
}

class _MarksPageState extends ConsumerState<MarksPage> {
  /// What the student picked; until then the latest is shown.
  String? _picked;

  Future<void> _refresh() async {
    ref.invalidate(markCourseProvider);
    ref.invalidate(marksOverviewProvider);
    try {
      await ref.read(marksOverviewProvider.future);
    } catch (_) {/* the page shows it */}
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(marksOverviewProvider);
    final trimester = _picked ?? overview.valueOrNull?.selected;

    return PageScaffold(
      title: 'Course Marks',
      onRefresh: _refresh,
      body: Stacked(
        children: [
          Reveal(
            child: overview.when(
              loading: () => const LoadingState(label: 'Finding your courses…'),
              error: (e, _) => ErrorState(
                title: 'Couldn’t load trimesters',
                message: '$e',
                onRetry: () => ref.invalidate(marksOverviewProvider),
              ),
              data: (page) => page.trimesters.isEmpty
                  ? const EmptyState(
                      icon: AppIcons.marks, title: 'No trimesters available')
                  : SegmentedControl<String?>(
                      expand: false,
                      value: trimester,
                      options: [
                        for (final o in page.trimesters)
                          SegmentOption<String?>(
                              o.value, stripTermCode(o.label)),
                      ],
                      onChanged: (v) => setState(() => _picked = v),
                    ),
            ),
          ),
          if (trimester != null)
            AnimatedSwitcher(
              duration: Motion.medium,
              child: _MarksList(key: ValueKey(trimester), trimester: trimester),
            )
          else if (overview.valueOrNull?.trimesters.isNotEmpty ?? false)
            const EmptyState(
              icon: AppIcons.marks,
              hue: Hue.peach,
              title: 'Pick a trimester',
              message: 'Choose a trimester above to see its marks.',
              compact: true,
            ),
        ],
      ),
    );
  }
}

/// Loads the course list for the trimester, then renders one section per course
/// that independently fetches its own marks.
class _MarksList extends ConsumerWidget {
  final String trimester;
  const _MarksList({super.key, required this.trimester});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(markCoursesProvider(trimester));
    return courses.when(
      loading: () => const LoadingState(label: 'Finding your courses…'),
      error: (e, _) => ErrorState(
        title: 'Couldn’t load courses',
        message: '$e',
        onRetry: () => ref.invalidate(markCoursesProvider(trimester)),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: AppIcons.marks,
            title: 'No courses',
            message: 'No courses found for this trimester.',
          );
        }
        return ResponsiveGrid(
          maxColumns: 2,
          stretch: false,
          spacing: Spacing.xl,
          runSpacing: Spacing.xl,
          children: [
            for (final (i, c) in list.indexed)
              Reveal(
                index: i,
                child: _CourseSection(trimester: trimester, course: c),
              ),
          ],
        );
      },
    );
  }
}

/// One course — watches its own per-course provider and fills in when its marks
/// arrive, so courses appear independently as they load.
class _CourseSection extends ConsumerWidget {
  final String trimester;
  final TrimesterOption course;
  const _CourseSection({required this.trimester, required this.course});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (trimester: trimester, course: course.value);
    final marks = ref.watch(markCourseProvider(key));
    // Code and title from the dropdown label, e.g. "CSE 2217: Data Structure".
    final label = course.label;
    final (code, labelTitle) = splitCourseLabel(label);
    final markTitle = marks.maybeWhen(
      data: (cm) => cm != null && cm.title.isNotEmpty ? cm.title : null,
      orElse: () => null,
    );

    final total = marks.maybeWhen(
      data: (cm) => cm?.totalObtained != null
          ? StatusBadge(
              'Total ${formatMarks(cm!.totalObtained!)} / ${formatMarks(cm.totalMax ?? 100.0)}',
              tone: StatusTone.accent)
          : null,
      orElse: () => null,
    );

    final header = Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: CourseName(
              code: code,
              title: labelTitle ?? markTitle,
              titleStyle: context.text.titleLarge,
            ),
          ),
          if (total != null) ...[
            const SizedBox(width: Spacing.md),
            Flexible(child: Align(alignment: Alignment.topRight, child: total)),
          ],
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        AnimatedSize(
          duration: Motion.medium,
          curve: Motion.emphasized,
          alignment: Alignment.topCenter,
          child: marks.when(
            loading: () => const LoadingState(verticalPadding: Spacing.md),
            error: (e, _) => InfoNote(
              tone: StatusTone.danger,
              icon: AppIcons.error,
              text: 'Couldn’t load this course.',
              action: TextButton(
                onPressed: () => ref.invalidate(markCourseProvider(key)),
                child: const Text('Retry'),
              ),
            ),
            data: (cm) {
              if (cm == null) {
                return const InfoNote(
                    icon: AppIcons.pending, text: 'Marks not entered yet.');
              }
              return _CourseMarksView(cm);
            },
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context
                .push(CourseMarksPage(trimester: trimester, course: course)),
            icon: const Icon(AppIcons.results, size: 18),
            label: const Text('Rank, attendance and teacher'),
          ),
        ),
      ],
    );
  }
}

/// Attendance line and a marks table (component | marks) with a Total row.
class _CourseMarksView extends StatelessWidget {
  final CourseMarks c;
  const _CourseMarksView(this.c);

  @override
  Widget build(BuildContext context) {
    final totalMax = c.totalMax ?? 100.0;

    final rows = <List<String>>[
      for (final comp in c.components) [comp.name, formatMark(comp)],
      if (c.totalObtained != null)
        [
          'Total',
          '${formatMarks(c.totalObtained!)} / ${formatMarks(totalMax)}'
        ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.totalClass != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.xxs),
            child: Text(
              'Attendance ${c.present ?? 0}/${c.totalClass} classes '
              '(${c.attendancePct.toStringAsFixed(0)}%)',
              style: context.text.bodySmall,
            ),
          ),
        const SizedBox(height: Spacing.md),
        if (rows.isEmpty)
          const InfoNote(icon: AppIcons.pending, text: 'Marks not entered yet.')
        else
          SimpleTable(
            columns: const ['Assessment', 'Marks'],
            rows: rows,
            emphasizeLast: c.totalObtained != null,
          ),
      ],
    );
  }
}
