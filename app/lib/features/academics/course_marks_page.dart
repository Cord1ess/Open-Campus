import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../common/weekly_slots.dart';
import '../dashboard/dashboard_controller.dart';
import 'marks_model.dart';

/// Trim a trailing ".00" but keep meaningful decimals (e.g. 4.50).
String formatMarks(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// What the student got: "16.50", "Absent", or a dash before it is entered.
String formatMark(MarkComponent c) => c.obtained != null
    ? formatMarks(c.obtained!)
    : c.absent
        ? 'Absent'
        : '—';

/// One course: marks with every single test, standing in the class, the classes
/// held with punch times, and the teacher.
class CourseMarksPage extends ConsumerWidget {
  final String trimester;
  final TrimesterOption course;
  const CourseMarksPage(
      {super.key, required this.trimester, required this.course});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (trimester: trimester, course: course.value);
    final marks = ref.watch(markCourseProvider(key));
    final details = ref.watch(courseDetailsProvider(key));
    final (code, title) = splitCourseLabel(course.label);

    return PageScaffold(
      title: 'Course',
      body: Stacked(
        children: [
          CourseName(
              code: code, title: title, titleStyle: context.text.headlineSmall),
          details.when(
            loading: () => Stacked(children: [
              _Marks(marks),
              const LoadingState(label: 'Comparing with your class…'),
            ]),
            error: (e, _) => Stacked(children: [
              _Marks(marks),
              ErrorState(
                title: 'Couldn’t load the rest of this course',
                message: '$e',
                onRetry: () => ref.invalidate(courseDetailsProvider(key)),
              ),
            ]),
            data: (d) => Stacked(children: [
              _Standing(marks: marks.valueOrNull, details: d),
              TwoColumn(
                spacing: Spacing.xl,
                left: Stacked(children: [
                  _Marks(marks),
                  if (d.teacher != null) _Teacher(d.teacher!),
                ]),
                right: Stacked(children: [
                  if (d.schedule.isNotEmpty)
                    WeeklySlots(title: 'Class times', slots: d.schedule),
                  _Classes(d.classes),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Standing extends StatelessWidget {
  final CourseMarks? marks;
  final CourseDetails details;
  const _Standing({required this.marks, required this.details});

  @override
  Widget build(BuildContext context) {
    final d = details;
    if (d.rank == null || d.students == null) {
      return const InfoNote(
          icon: AppIcons.pending,
          text: 'Your rank appears once marks are entered.');
    }
    final total = marks?.totalObtained;
    final max = marks?.totalMax;
    return StatStrip(items: [
      if (total != null)
        StatBlock(
          label: 'Your marks',
          value: formatMarks(total),
          note: [
            if (max != null) 'of ${formatMarks(max)}',
            if (d.grade != null) 'grade ${d.grade}',
          ].join(' · '),
        ),
      StatBlock(
          label: 'Rank in class',
          value: '${d.rank}',
          note: 'of ${d.students} students'),
      if (d.average != null)
        StatBlock(
          label: 'Class average',
          value: formatMarks(d.average!),
          note: total == null
              ? null
              : switch (total - d.average!) {
                  > 0.005 && final above =>
                    'you’re ${formatMarks(above)} above',
                  < -0.005 && final below =>
                    'you’re ${formatMarks(-below)} below',
                  _ => 'the same as you',
                },
        ),
      if (d.highest != null)
        StatBlock(
          label: 'Highest',
          value: formatMarks(d.highest!),
          note: 'in the class',
        ),
    ]);
  }
}

class _Marks extends StatelessWidget {
  final AsyncValue<CourseMarks?> marks;
  const _Marks(this.marks);

  @override
  Widget build(BuildContext context) {
    final m = marks.valueOrNull;
    return Section(
      title: 'Marks',
      child: marks.isLoading
          ? const LoadingState(verticalPadding: Spacing.md)
          : marks.hasError
              ? const InfoNote(
                  tone: StatusTone.danger,
                  icon: AppIcons.error,
                  text: 'Couldn’t load the marks. Go back and try again.')
              : m == null || m.components.isEmpty
                  ? const InfoNote(
                      icon: AppIcons.pending, text: 'Marks not entered yet.')
                  : SimpleTable(
                      columns: const ['Assessment', 'Marks'],
                      rows: [
                        for (final c in m.components) ...[
                          _row(
                              c.rule == null ? c.name : '${c.name} · ${c.rule}',
                              c),
                          for (final t in c.tests) _row('    ${t.name}', t),
                        ],
                        if (m.totalObtained != null)
                          [
                            'Total',
                            _outOf(formatMarks(m.totalObtained!), m.totalMax)
                          ],
                      ],
                      emphasizeLast: m.totalObtained != null,
                    ),
    );
  }

  static List<String> _row(String name, MarkComponent c) =>
      [name, c.obtained == null ? formatMark(c) : _outOf(formatMark(c), c.max)];

  static String _outOf(String marks, double? max) =>
      max == null ? marks : '$marks / ${formatMarks(max)}';
}

/// The classes held, newest first. Long lists start folded.
class _Classes extends StatefulWidget {
  final List<ClassMeeting> classes;
  const _Classes(this.classes);

  @override
  State<_Classes> createState() => _ClassesState();
}

class _ClassesState extends State<_Classes> {
  static const _folded = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final classes = widget.classes;
    if (classes.isEmpty) {
      return const Section(
        title: 'Attendance',
        child: InfoNote(icon: AppIcons.pending, text: 'No classes held yet.'),
      );
    }
    final attended =
        classes.where((c) => c.status == 'present' || c.status == 'late');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          title: 'Attendance',
          trailing: Text('${attended.length} of ${classes.length}'),
          children: [
            for (final c in _all ? classes : classes.take(_folded))
              ListRow(
                title: '${shortDay(weekdayName(c.date))}, '
                    '${c.date.day} ${monthShort(c.date)}',
                subtitle:
                    c.punchedAt == null ? null : 'Punched in ${c.punchedAt}',
                trailing: switch (c.status) {
                  'present' =>
                    const StatusBadge('Present', tone: StatusTone.success),
                  'absent' =>
                    const StatusBadge('Absent', tone: StatusTone.danger),
                  'late' => const StatusBadge('Late', tone: StatusTone.warning),
                  _ => const StatusBadge('Unknown'),
                },
              ),
          ],
        ),
        if (classes.length > _folded)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: Spacing.sm),
              child: TextButton(
                onPressed: () => setState(() => _all = !_all),
                child: Text(
                    _all ? 'Show fewer' : 'Show all ${classes.length} classes'),
              ),
            ),
          ),
      ],
    );
  }
}

class _Teacher extends StatelessWidget {
  final CourseTeacher teacher;
  const _Teacher(this.teacher);

  @override
  Widget build(BuildContext context) {
    final t = teacher;
    final about = [
      if (t.designation != null) t.designation!,
      if (t.room != null) 'Room ${t.room}',
    ].join(' · ');
    return Stacked(children: [
      RowGroup(
        title: 'Teacher',
        children: [
          ListRow(
            icon: AppIcons.faculty,
            title: t.initials == null ? t.name : '${t.name} (${t.initials})',
            subtitle: about,
            subtitleLines: 2,
          ),
          if (t.email != null)
            ListRow(
              icon: AppIcons.email,
              title: t.email!,
              external: true,
              onTap: () => openExternal(
                context,
                Uri(scheme: 'mailto', path: t.email).toString(),
                failure: 'No email app available.',
                schemes: const {'mailto'},
              ),
            ),
        ],
      ),
      if (t.counselling.isNotEmpty)
        WeeklySlots(title: 'Counselling hours', slots: t.counselling),
    ]);
  }
}
