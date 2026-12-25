import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_state.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../profile/profile_button.dart';
import 'all_terms.dart';
import 'course_page.dart';
import 'course_standing.dart';
import 'term_courses.dart';

enum CoursesTab { now, all }

/// What the Courses tab shows; other pages set it before they send you there.
final coursesTabProvider = StateProvider((ref) {
  ref.watch(sessionEpochProvider);
  return CoursesTab.now;
});

/// The student's courses: how this trimester's are going, and the grades of all
/// trimesters.
class CoursesPage extends ConsumerStatefulWidget {
  const CoursesPage({super.key});

  @override
  ConsumerState<CoursesPage> createState() => _CoursesPageState();
}

class _CoursesPageState extends ConsumerState<CoursesPage> {
  String? _open;

  Future<void> _refresh() async {
    if (ref.read(coursesTabProvider) == CoursesTab.all) {
      return ref.refreshAll([resultsProvider, courseHistoryProvider]);
    }
    ref.invalidate(markCourseProvider);
    ref.invalidate(marksOverviewProvider);
    await ref.refreshAll([attendanceProvider, homeProvider]);
  }

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isExpanded(context);
    final courses = ref.watch(termCoursesProvider);
    final tab = ref.watch(coursesTabProvider);
    final now = tab == CoursesTab.now;
    final split = now && wide && courses.isNotEmpty;
    final open =
        courses.where((c) => c.key == _open).firstOrNull ?? courses.firstOrNull;

    final list = ResourceView(
      provider: attendanceProvider,
      loadingLabel: 'Loading your courses…',
      errorTitle: 'Couldn’t load your courses',
      builder: (attendance) => courses.isEmpty
          ? const EmptyState(
              icon: AppIcons.course,
              title: 'No courses yet',
              message: 'They appear here once you’re registered for a '
                  'trimester.',
            )
          : Stacked(
              gap: Spacing.lg,
              children: [
                Reveal(
                  child: StatStrip(items: [
                    if (attendance.percent case final pct?)
                      StatBlock(
                        label: 'Attendance',
                        value: '${pct.round()}%',
                        numeric: pct,
                        format: (v) => '${v.round()}%',
                        note: '${attendance.attended} of ${attendance.held} '
                            'classes',
                      ),
                    if (courses.fold<double>(
                            0, (sum, c) => sum + (c.budget?.marksLost ?? 0))
                        case final lost)
                      StatBlock(
                        label: 'Lost to absences',
                        value: formatMarks(lost),
                        note: lost == 1 ? 'mark' : 'marks',
                        valueColor: lost > 0
                            ? context.palette.tone(StatusTone.danger).ink
                            : null,
                      ),
                  ]),
                ),
                RowGroup(
                  children: [
                    for (final (i, c) in courses.indexed)
                      Reveal(
                        index: i + 1,
                        child: _CourseRow(
                          c,
                          selected: split && c.key == open?.key,
                          onTap: () => split
                              ? setState(() => _open = c.key)
                              : context.push(
                                  CoursePage(code: c.code, title: c.title)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );

    return PageScaffold(
      title: 'Courses',
      tabs: SegmentedControl<CoursesTab>(
        value: tab,
        onChanged: (t) => ref.read(coursesTabProvider.notifier).state = t,
        options: const [
          SegmentOption(CoursesTab.now, 'This term'),
          SegmentOption(CoursesTab.all, 'All terms'),
        ],
      ),
      actions: const [ProfileButton()],
      onRefresh: _refresh,
      side: split ? list : null,
      sideWidth: 380,
      sideFirst: true,
      body: !now
          ? const AllTerms()
          : split
              ? CourseView(
                  key: ValueKey(open!.key), code: open.code, title: open.title)
              : list,
    );
  }
}

/// A course with its marks so far and what is left of its free absences.
class _CourseRow extends ConsumerWidget {
  final TermCourse course;
  final bool selected;
  final VoidCallback onTap;
  const _CourseRow(this.course, {required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref
        .watch(marksKeyProvider(
            (course: course.key, term: ref.watch(currentTermProvider))))
        .valueOrNull;
    final standing = key == null
        ? null
        : CourseStanding.of(ref.watch(markCourseProvider(key)).valueOrNull);
    final budget = course.budget;
    final (absences, tone) = budget == null
        ? ('No class held yet', StatusTone.neutral)
        : absenceSummary(budget);
    final calm = tone == StatusTone.neutral;

    return RowFrame(
      onTap: onTap,
      selected: selected,
      leading: CourseTile(course.code),
      trailing: AnimatedSwitcher(
        duration: Motion.effectsTime,
        child: standing == null
            ? const SizedBox()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatMarks(standing.got),
                      style: context.text.titleMedium
                          ?.copyWith(fontFeatures: tabularFigures)),
                  Text('of ${formatMarks(standing.outOf)}',
                      style: context.text.bodySmall),
                ],
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          CourseName(
            code: course.code,
            title: course.title,
            extra: course.section == null ? null : 'Section ${course.section}',
          ),
          Text(absences,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: calm ? null : context.palette.tone(tone).ink,
                fontWeight: calm ? null : FontWeight.w600,
              )),
        ],
      ),
    );
  }
}
