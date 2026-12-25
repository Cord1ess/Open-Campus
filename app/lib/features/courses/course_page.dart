import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/attendance_rules.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/marks_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../faculty/teacher_list.dart';
import '../schedule/schedule_state.dart';
import '../schedule/week_math.dart';
import '../schedule/week_view.dart';
import 'course_standing.dart';
import 'term_courses.dart';

/// Everything about one course, as a page. [term] is a [termCode]; without it the
/// course is one of the current trimester.
class CoursePage extends ConsumerWidget {
  final String code;
  final String? title;
  final int? term;
  const CoursePage({super.key, required this.code, this.title, this.term});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: splitCourseLabel(code).$1,
        onRefresh: () => refreshCourse(ref, code, term),
        body: CourseView(code: code, title: title, term: term),
      );
}

CourseInTerm _of(WidgetRef ref, String code, int? term) =>
    (course: courseKey(code), term: term ?? ref.read(currentTermProvider));

Future<void> refreshCourse(WidgetRef ref, String code, int? term) async {
  final key = ref.read(marksKeyProvider(_of(ref, code, term))).valueOrNull;
  if (key == null) {
    ref.invalidate(marksOverviewProvider);
    return;
  }
  ref.invalidate(courseDetailsProvider(key));
  try {
    ref.invalidate(markCourseProvider(key));
    await ref.read(markCourseProvider(key).future);
  } catch (_) {/* the page shows it */}
}

/// How the course is going (marks, what they lead to, standing in the class) and
/// when and with whom it is.
class CourseView extends ConsumerWidget {
  final String code;
  final String? title;
  final int? term;
  const CourseView({super.key, required this.code, this.title, this.term});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = courseKey(code);
    final current = ref.watch(currentTermProvider);
    final running = term == null || term == current;
    final course = !running
        ? null
        : ref.watch(termCoursesProvider).where((c) => c.key == id).firstOrNull;

    final location = ref
        .watch(marksKeyProvider((course: id, term: running ? current : term!)));
    final key = location.valueOrNull;
    final marks = key == null ? null : ref.watch(markCourseProvider(key));
    final details = key == null ? null : ref.watch(courseDetailsProvider(key));
    final d = details?.valueOrNull;

    void retry() {
      if (key == null) {
        ref.invalidate(marksOverviewProvider);
      } else {
        ref.invalidate(markCourseProvider(key));
        ref.invalidate(courseDetailsProvider(key));
      }
    }

    final error = location.error ?? marks?.error;
    final loading = location.isLoading || (marks?.isLoading ?? false);
    final hours = d?.teacher?.counselling ?? const <WeeklySlot>[];

    return Stacked(
      children: [
        Reveal(
          child: _Hero(
            code: code,
            title: title ?? course?.title,
            subtitle: [
              if (course?.section != null) 'Section ${course!.section}',
              if (!running) termName(term!) ?? 'Trimester $term',
            ].join(' · '),
            standing: CourseStanding.of(marks?.valueOrNull),
            grade: d?.grade,
            loading: loading,
          ),
        ),
        if (error != null)
          ErrorState(
            title: 'Couldn’t load the marks',
            message: '$error',
            onRetry: retry,
            compact: true,
          ),
        if (d != null && d.rank != null && d.students != null)
          Reveal(index: 1, child: _ClassStanding(d, marks?.valueOrNull)),
        ResponsiveGrid(
          minWidth: 340,
          maxColumns: 2,
          spacing: Spacing.xl,
          children: [
            Reveal(
              index: 2,
              child: Stacked(children: [
                if (marks?.valueOrNull case final m?
                    when m.components.isNotEmpty) ...[
                  _Assessments(m),
                  if (d?.grade == null)
                    if (CourseStanding.of(m) case final s? when !s.complete)
                      _Goals(s),
                ] else if (!loading && error == null)
                  const InfoNote(
                      icon: AppIcons.marks,
                      text: 'No marks yet. They appear here as your teacher '
                          'enters them.'),
              ]),
            ),
            Reveal(
              index: 3,
              child: Stacked(children: [
                if (course?.attendance != null ||
                    (d?.classes.isNotEmpty ?? false))
                  _Attendance(course: course, meetings: d?.classes ?? const []),
                if (d?.teacher case final teacher?)
                  _Teacher(teacher, canMeet: running && hours.isNotEmpty),
                if (running) _Times(code: code, details: d),
                if (details?.isLoading ?? false)
                  const LoadingState(label: 'Loading class dates and teacher…')
                else if (details?.hasError ?? false)
                  ErrorState(
                    title: 'Couldn’t load the class dates and teacher',
                    message: '${details!.error}',
                    onRetry: retry,
                    compact: true,
                  ),
              ]),
            ),
          ],
        ),
      ],
    );
  }
}

/// The course in its colour: what was earned so far and where that leads.
class _Hero extends ConsumerWidget {
  final String code;
  final String? title;
  final String subtitle;
  final CourseStanding? standing;
  final String? grade;
  final bool loading;
  const _Hero({
    required this.code,
    required this.title,
    required this.subtitle,
    required this.standing,
    required this.grade,
    required this.loading,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ref.courseColors(context, code);
    final ink = colors.onCard;
    final s = standing;
    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CourseName(
            code: code,
            title: title,
            extra: subtitle,
            color: ink,
            titleStyle: context.text.titleLarge,
            maxLines: 3,
          ),
          AnimatedSize(
            duration: Motion.spatialFastTime,
            curve: Motion.settle,
            alignment: Alignment.topCenter,
            child: s == null && grade == null
                ? SizedBox(
                    width: double.infinity,
                    child: loading
                        ? Padding(
                            padding: const EdgeInsets.only(top: Spacing.lg),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child:
                                  ExpressiveLoader(size: 32, color: colors.ink),
                            ),
                          )
                        : null,
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: Spacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (s != null)
                              Expanded(
                                child: StatBlock(
                                  large: true,
                                  label: s.complete ? 'Total' : 'So far',
                                  value: formatMarks(s.got),
                                  note: 'of ${formatMarks(s.outOf)} marks',
                                ),
                              ),
                            Expanded(
                              child: StatBlock(
                                large: true,
                                label: grade != null
                                    ? 'Grade'
                                    : s!.complete
                                        ? 'That makes'
                                        : 'At this rate',
                                value: grade ?? s!.pace.letter,
                                note:
                                    s == null ? null : '${s.percent.round()}%',
                              ),
                            ),
                          ],
                        ),
                        if (s != null) ...[
                          const SizedBox(height: Spacing.lg),
                          WavyProgress(
                            label: 'Marks so far',
                            value: s.got / math.max(100, s.outOf),
                            color: colors.ink,
                            trackColor: ink.withValues(alpha: 0.16),
                          ),
                          if (!s.complete)
                            Padding(
                              padding: const EdgeInsets.only(top: Spacing.xs),
                              child: Text(
                                  '${formatMarks(s.left)} of 100 marks are '
                                  'still to come',
                                  style: context.text.bodySmall
                                      ?.copyWith(color: ink)),
                            ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Rank, average and best of the class.
class _ClassStanding extends StatelessWidget {
  final CourseDetails d;
  final CourseMarks? marks;
  const _ClassStanding(this.d, this.marks);

  @override
  Widget build(BuildContext context) {
    final above = d.average == null
        ? null
        : marks?.totalObtained?.let((t) => t - d.average!);
    return StatStrip(items: [
      StatBlock(
          label: 'Rank in class', value: '${d.rank}', note: 'of ${d.students}'),
      if (d.average != null)
        StatBlock(
          label: 'Class average',
          value: formatMarks(d.average!),
          note: above == null
              ? null
              : above.abs() < 0.005
                  ? 'the same as you'
                  : 'you’re ${formatMarks(above.abs())} '
                      '${above > 0 ? 'above' : 'below'}',
        ),
      if (d.highest != null)
        StatBlock(label: 'Best mark', value: formatMarks(d.highest!)),
    ]);
  }
}

extension _Let<T extends Object> on T {
  R let<R>(R Function(T) f) => f(this);
}

class _Assessments extends StatelessWidget {
  final CourseMarks marks;
  const _Assessments(this.marks);

  static String _value(MarkComponent c) => switch (c) {
        MarkComponent(absent: true, obtained: null) => 'Absent',
        MarkComponent(obtained: final got?, max: final max?) =>
          '${formatMarks(got)} / ${formatMarks(max)}',
        MarkComponent(obtained: final got?) => formatMarks(got),
        _ => '—',
      };

  @override
  Widget build(BuildContext context) => RowGroup(
        title: 'Marks',
        trailing: marks.totalObtained == null
            ? null
            : Text('Total ${formatMarks(marks.totalObtained!)}'),
        children: [
          for (final c in marks.components)
            if (c.tests.isEmpty)
              ListRow(title: c.name, subtitle: c.rule, value: _value(c))
            else
              ExpandRow(
                title: c.name,
                subtitle: c.rule,
                trailing: Text(_value(c),
                    style: context.text.titleSmall
                        ?.copyWith(fontFeatures: tabularFigures)),
                child: Column(
                  children: [
                    for (final t in c.tests)
                      KeyValueRow(label: t.name, value: _value(t)),
                  ],
                ),
              ),
        ],
      );
}

/// What each grade still takes.
class _Goals extends StatelessWidget {
  final CourseStanding standing;
  const _Goals(this.standing);

  @override
  Widget build(BuildContext context) => RowGroup(
        title: 'To finish with',
        trailing: Text('of the ${formatMarks(standing.left)} marks left'),
        children: [
          for (final g in standing.goals.take(5))
            ListRow(
              leading: SizedBox(
                width: 28,
                child: Text(g.grade.letter, style: context.text.titleMedium),
              ),
              title: g.needs == 0
                  ? 'Already yours'
                  : 'Get ${formatMarks((g.needs * 2).ceil() / 2)}',
              value: g.needs == 0
                  ? null
                  : '${(g.needs / standing.left * 100).ceil()}%',
            ),
        ],
      );
}

/// Every class held as a dot, and what the absences mean.
class _Attendance extends StatelessWidget {
  final TermCourse? course;
  final List<ClassMeeting> meetings; // newest first
  const _Attendance({required this.course, required this.meetings});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = course?.attendance;
    final held = a?.totalHeld ?? meetings.length;
    final missed =
        a?.absent ?? meetings.where((m) => m.status == 'absent').length;
    final budget = course?.budget;

    Color dot(String status) => switch (status) {
          'absent' => p.tone(StatusTone.danger).ink,
          'late' => p.tone(StatusTone.warning).ink,
          'present' => p.tone(StatusTone.success).ink,
          _ => context.scheme.outline,
        };

    return Section(
      title: 'Attendance',
      trailing: held == 0 ? null : Text('${held - missed} of $held classes'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            child: held == 0
                ? const Text('No class held yet.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (budget != null) _budget(context, budget),
                      if (meetings.isNotEmpty) ...[
                        if (budget != null) const SizedBox(height: Spacing.lg),
                        Semantics(
                          label: 'Missed $missed of $held classes',
                          child: Wrap(
                            spacing: 5,
                            runSpacing: 5,
                            children: [
                              for (final m in meetings.reversed)
                                Tooltip(
                                  message: '${_date(m)}: ${m.status}',
                                  child: StatusDot(dot(m.status), size: 14),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          if (meetings.isNotEmpty) ...[
            const SizedBox(height: groupGap * 2),
            GroupSlot(
              index: 0,
              count: 1,
              child: ExpandRow(
                title: 'Every class',
                child: Column(
                  children: [
                    for (final m in meetings)
                      KeyValueRow(
                        label: _date(m),
                        value: [
                          m.status[0].toUpperCase() + m.status.substring(1),
                          if (m.punchedAt != null) m.punchedAt!,
                        ].join(' · '),
                        valueColor: m.status == 'absent'
                            ? p.tone(StatusTone.danger).ink
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _date(ClassMeeting m) => '${shortDay(weekdayName(m.date))} '
      '${m.date.day} ${monthShort(m.date)}';

  Widget _budget(BuildContext context, AttendanceBudget b) {
    final (text, tone) = absenceSummary(b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text,
            style: context.text.titleMedium?.copyWith(
                color: tone == StatusTone.neutral
                    ? null
                    : context.palette.tone(tone).ink)),
        Text(
            '${b.freeAbsences} ${b.freeAbsences == 1 ? 'is' : 'are'} free, '
            'then each costs $kDeductionPerExtraAbsence marks. '
            'You missed ${b.absences}.',
            style: context.text.bodySmall),
      ],
    );
  }
}

/// The class times and the teacher's counselling hours in one small week.
class _Times extends ConsumerWidget {
  final String code;
  final CourseDetails? details;
  const _Times({required this.code, required this.details});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = courseKey(code);
    final routine = ref.watch(homeProvider).dataOrNull?.routine ?? const [];
    final own = [
      for (final s in routine)
        if (courseKey(s.courseCode) == id) s
    ];
    final teacher = details?.teacher;
    if (own.isEmpty && (teacher?.counselling.isEmpty ?? true)) {
      return const SizedBox();
    }
    final rooms = {
      for (final s in details?.schedule ?? const <WeeklySlot>[])
        if (s.room != null) s.room!,
    };
    return Section(
      title: 'Every week',
      trailing: rooms.isEmpty ? null : Text('Room ${rooms.join(', ')}'),
      child: WeekCalendar(
        hourHeight: 44,
        events: [
          for (final e in classEvents(context, ref, own))
            WeekEvent(
                id: e.id,
                day: e.day,
                start: e.start,
                end: e.end,
                title: 'Class',
                colors: e.colors),
          if (teacher != null)
            ...meetingEvents(
                context,
                meetingTimes(
                    ScheduleTeacher.ofCourse(teacher),
                    teacher.counselling,
                    [for (final s in routine) s.weekTime].nonNulls.toList())),
        ],
      ),
    );
  }
}

class _Teacher extends ConsumerWidget {
  final CourseTeacher teacher;
  final bool canMeet;
  const _Teacher(this.teacher, {required this.canMeet});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ScheduleTeacher.ofCourse(teacher);
    final placed =
        ref.watch(scheduleTeachersProvider).any((t) => t.id == entry.id);
    return RowGroup(
      title: 'Teacher',
      children: [
        ListRow(
          leading: TeacherTile(entry.short, size: 40),
          title: teacher.name,
          subtitle: [
            if (teacher.designation != null) teacher.designation!,
            if (teacher.room != null) 'Room ${teacher.room}',
          ].join(' · '),
          subtitleLines: 2,
        ),
        if (teacher.email != null)
          ListRow(
            icon: AppIcons.email,
            title: teacher.email!,
            external: true,
            onTap: () => openExternal(
              context,
              Uri(scheme: 'mailto', path: teacher.email).toString(),
              failure: 'No email app available.',
              schemes: const {'mailto'},
            ),
          ),
        if (canMeet)
          ListRow(
            icon: placed ? AppIcons.check : AppIcons.calendar,
            title: placed
                ? 'Counselling is on your schedule'
                : 'Put counselling on my schedule',
            chevron: false,
            onTap: () =>
                ref.read(scheduleTeachersProvider.notifier).toggle(entry),
          ),
      ],
    );
  }
}
