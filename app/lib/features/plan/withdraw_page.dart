import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/course_history_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../common/open_ucam.dart';
import '../courses/course_goals.dart';
import '../courses/course_standing.dart';
import '../courses/term_courses.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'next_term.dart';
import 'retakes_page.dart';
import 'scholarship.dart';
import 'to_graduate.dart';
import 'transcript.dart';
import 'withdraw.dart';

/// What staying in a running course and leaving it come to: marks, GPA, money and
/// the courses after it. It only shows them; withdrawing is done in UCAM.
class WithdrawPage extends ConsumerStatefulWidget {
  final String code;
  final String? title;
  const WithdrawPage({super.key, required this.code, this.title});

  @override
  ConsumerState<WithdrawPage> createState() => _WithdrawPageState();
}

class _WithdrawPageState extends ConsumerState<WithdrawPage> {
  @override
  void initState() {
    super.initState();
    // For what a retake costs.
    ref.ensureLoaded([billProvider]);
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Withdraw or stay?',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) {
            final transcript = ref.watch(transcriptProvider)!;
            final key = normalizeCourseCode(splitCourseLabel(widget.code).$1);
            final course = transcript.running(key);
            return course == null || (course.credit ?? 0) <= 0
                ? const EmptyState(
                    icon: AppIcons.course,
                    title: 'Not among your running courses',
                    message: 'UCAM’s course history doesn’t list this course '
                        'for this trimester, so there is nothing to compare.',
                  )
                : _Choice(transcript, course, title: widget.title);
          },
        ),
      );
}

class _Choice extends ConsumerStatefulWidget {
  final Transcript transcript;
  final HistoryCourse course;
  final String? title;
  const _Choice(this.transcript, this.course, {this.title});

  @override
  ConsumerState<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends ConsumerState<_Choice> {
  // Typed marks and the picked grade stay on this page and go with it.
  final _got = TextEditingController();
  final _outOf = TextEditingController();
  double? _pass;

  @override
  void dispose() {
    _got.dispose();
    _outOf.dispose();
    super.dispose();
  }

  static double? _number(TextEditingController field) =>
      double.tryParse(field.text.trim().replaceFirst(',', '.'));

  @override
  Widget build(BuildContext context) {
    final transcript = widget.transcript, course = widget.course;
    final key = normalizeCourseCode(course.courseCode!);
    final location = ref.watch(marksKeyProvider((
      course: courseKey(course.courseCode!),
      term: ref.watch(currentTermProvider)
    )));
    final at = location.valueOrNull;
    final marks = at == null ? null : ref.watch(markCourseProvider(at));
    final loading = location.isLoading || (marks?.isLoading ?? false);

    final known = CourseStanding.of(marks?.valueOrNull);
    final asks = !loading &&
        !hasMidMark(marks?.valueOrNull) &&
        !(known?.complete ?? false);
    final got = _number(_got), outOf = _number(_outOf);
    final typed = !asks || got == null || outOf == null
        ? null
        : withMark(known, got, outOf);
    final standing = typed ?? known;

    final running = ref.watch(runningCoursesProvider);
    final expected = ref.watch(runningGradesProvider);
    final others = [
      for (final c in running)
        if (c.key != key)
          if (expected[c.key] case final range?)
            gradeOf(c.course, range.likely),
    ];
    final otherCourses = running.where((c) => c.key != key);
    final passPoint = _pass ??
        likelyPass(
            standing, ref.watch(usualGradesProvider).of(CourseKind.of(course)));
    final choice = WithdrawChoice.of(
      transcript,
      course,
      passPoint: passPoint,
      others: others,
      otherCredits: otherCourses.fold(0.0, (sum, c) => sum + c.course.credit!),
    );
    final map = ref.watch(degreeMapProvider);
    final waiting = map == null ? null : waitingFor(map, transcript, key);

    return TwoColumn(
      sideWidth: 360,
      sideOnTop: true,
      side: Stacked(gap: Spacing.lg, children: [
        Reveal(
          child: _ToPass(
            code: course.courseCode!,
            title: widget.title ?? course.courseName,
            standing: standing,
            loading: loading,
          ),
        ),
        if (asks)
          Reveal(
            index: 1,
            child: _MidMark(
              got: _got,
              outOf: _outOf,
              failed: location.hasError || (marks?.hasError ?? false),
              wrong: got != null && outOf != null && typed == null,
              onChanged: () => setState(() {}),
            ),
          ),
        const Reveal(index: 2, child: _Where()),
      ]),
      main: Stacked(children: [
        Reveal(
          index: 1,
          child: _Endings(
            choice,
            course: course,
            passPoint: passPoint,
            onPass: (v) => setState(() => _pass = v),
            missing: otherCourses.length - others.length,
          ),
        ),
        if (standing != null && !standing.complete && standing.canPass)
          Reveal(index: 2, child: CourseGoals(standing, all: true)),
        Reveal(index: 3, child: _Scholarship(choice)),
        if (waiting != null && waiting.isNotEmpty)
          Reveal(
            index: 4,
            child: RowGroup(
              title: 'Courses that wait for this one',
              trailing: Text('${waiting.length}'),
              children: [
                for (final c in waiting)
                  ListRow(title: c.title, subtitle: c.code),
                const ListRow(
                  icon: AppIcons.info,
                  title: 'They open once you pass',
                  subtitle: 'Withdrawing and failing hold them up alike.',
                ),
              ],
            ),
          ),
      ]),
    );
  }
}

/// What the rest of the course has to bring to pass it.
class _ToPass extends StatelessWidget {
  final String code;
  final String? title;
  final CourseStanding? standing;
  final bool loading;
  const _ToPass(
      {required this.code,
      required this.title,
      required this.standing,
      required this.loading});

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.tone(StatusTone.accent);
    final s = standing;
    final (value, note) = switch (s) {
      null => (
          '—',
          loading ? 'Loading the marks…' : 'No marks to go by yet',
        ),
      _ when s.toPass == 0 => (
          'Passed',
          'You already have the ${passGrade.minMark} marks it takes',
        ),
      _ when !s.canPass => (
          'Out of reach',
          'All ${formatMarks(s.left)} marks left would bring you to '
              '${formatMarks(s.got + s.left)} of the ${passGrade.minMark} it '
              'takes',
        ),
      _ => (
          '${formatMarks((s.toPass * 2).ceil() / 2)} of '
              '${formatMarks(s.left)}',
          'marks that are left, or '
              '${(s.toPass / s.left * 100).ceil().clamp(1, 100)}%',
        ),
    };
    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CourseName(
              code: code, title: title, color: colors.onCard, maxLines: 3),
          const SizedBox(height: Spacing.lg),
          StatBlock(
              label: 'To pass you need', value: value, note: note, large: true),
          if (s != null) ...[
            const SizedBox(height: Spacing.lg),
            StatBlock(
              label: 'So far',
              value: '${s.percent.round()}%',
              note: '${formatMarks(s.got)} of ${formatMarks(s.outOf)} marks',
            ),
          ],
        ],
      ),
    );
  }
}

/// A field for the mid-term mark while UCAM doesn't have it.
class _MidMark extends StatelessWidget {
  final TextEditingController got, outOf;

  /// The marks couldn't be loaded.
  final bool failed;
  final bool wrong;
  final VoidCallback onChanged;
  const _MidMark(
      {required this.got,
      required this.outOf,
      required this.failed,
      required this.wrong,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController controller, String label) => Expanded(
          child: TextField(
            controller: controller,
            decoration: InputDecoration(labelText: label),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              LengthLimitingTextInputFormatter(6),
            ],
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => onChanged(),
          ),
        );
    return Section(
      title: 'Your mid-term mark',
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
                failed
                    ? 'The marks couldn’t be loaded. If you know your '
                        'mid-term mark, enter it.'
                    : 'UCAM doesn’t have it yet. If you know it, enter it.',
                style: context.text.bodyMedium),
            const SizedBox(height: Spacing.md),
            Row(children: [
              field(got, 'Got'),
              const SizedBox(width: Spacing.md),
              field(outOf, 'Out of'),
            ]),
            const SizedBox(height: Spacing.sm),
            Text(
              wrong
                  ? 'These don’t fit: a course has 100 marks in all, and you '
                      'can’t get more than the exam was out of.'
                  : 'It stays on this page: not sent anywhere and not saved.',
              style: context.text.bodySmall?.copyWith(
                  color: wrong
                      ? context.palette.tone(StatusTone.danger).ink
                      : null),
            ),
          ],
        ),
      ),
    );
  }
}

/// The three ways it can end, side by side where there is room.
class _Endings extends ConsumerWidget {
  final WithdrawChoice choice;
  final HistoryCourse course;
  final double passPoint;
  final ValueChanged<double> onPass;

  /// How many other courses have no grade to expect.
  final int missing;
  const _Endings(this.choice,
      {required this.course,
      required this.passPoint,
      required this.onPass,
      required this.missing});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perCredit = ref.watch(perCreditProvider);
    final price = perCredit == null ? null : perCredit * course.credit!;
    // Failed and withdrawn cost the same.
    final half = choice.withdraw.nextShare! < 1;

    Widget card(IconData icon, StatusTone tone, String title, CourseEnding e) =>
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(icon, size: 22, color: context.palette.tone(tone).ink),
                const SizedBox(width: Spacing.sm),
                Expanded(child: Text(title, style: context.text.titleMedium)),
              ]),
              const SizedBox(height: Spacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: StatBlock(
                      label: 'This trimester',
                      value: e.term?.toStringAsFixed(2) ?? '—',
                      note: 'GPA, ${credits(e.credits)} credits',
                    ),
                  ),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: StatBlock(
                      label: 'CGPA after it',
                      value: e.cgpa?.toStringAsFixed(2) ?? '—',
                      secretId: e.cgpa == null ? null : Secrets.cgpa,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              StatBlock(
                label: 'Still to pay for this course',
                value: switch (e.nextShare) {
                  null => 'Nothing more',
                  final share => price == null ? '—' : bdt(price * share),
                },
                note: switch (e.nextShare) {
                  null => 'No retake needed',
                  final share => share < 1
                      ? 'Taking it again, at half price'
                      : 'Taking it again, at full price',
                },
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          title: 'How it can end',
          children: [
            RowFrame(
              trailing: ChoiceMenu<double>(
                label: 'Grade if you pass',
                width: 116,
                options: [
                  for (final g in uiuGrades)
                    if (g.point > 0)
                      ChoiceOption(g.point, g.letter,
                          note: g.point.toStringAsFixed(2)),
                ],
                value: passPoint,
                onChanged: onPass,
              ),
              child: Text('Grade if you pass', style: context.text.titleSmall),
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        ResponsiveGrid(
          minWidth: 190,
          maxColumns: 3,
          spacing: Spacing.md,
          stretch: true,
          children: [
            card(AppIcons.success, StatusTone.success, 'Stay and pass',
                choice.pass),
            card(AppIcons.error, StatusTone.danger, 'Stay and fail',
                choice.fail),
            card(AppIcons.withdraw, StatusTone.warning, 'Withdraw',
                choice.withdraw),
          ],
        ),
        const SizedBox(height: Spacing.md),
        InfoNote(
          title: 'You get no money back in any of them',
          text: 'A course you withdraw from is paid in full. '
              '${half ? 'Taking it a second time is half price, whether you '
                  'failed or withdrew. After that it is full price.' : 'You '
                  'took it before, so the next time is full price, whether '
                  'you fail or withdraw.'} So the two cost the same and differ '
              'in your GPA. Check the price with UIU’s accounts office.',
        ),
        Padding(
          padding:
              const EdgeInsets.fromLTRB(Spacing.xs, Spacing.sm, Spacing.xs, 0),
          child: Text(
            [
              'Your other courses count with the grades in the GPA planner.',
              if (missing > 0)
                '$missing of them ${missing == 1 ? 'has' : 'have'} no grade '
                    'to expect yet and ${missing == 1 ? 'is' : 'are'} left '
                    'out of the averages.',
            ].join(' '),
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// Whether the merit scholarship is still possible when the course is left.
class _Scholarship extends StatelessWidget {
  final WithdrawChoice choice;
  const _Scholarship(this.choice);

  @override
  Widget build(BuildContext context) {
    final stay = choice.pass, leave = choice.withdraw;
    final need = credits(scholarshipCredits);
    final (icon, tone, title) = leave.hasScholarshipCredits
        ? (
            AppIcons.success,
            StatusTone.success,
            'You would keep enough credits'
          )
        : stay.hasScholarshipCredits
            ? (
                AppIcons.warning,
                StatusTone.warning,
                'Withdrawing leaves too few credits'
              )
            : (AppIcons.info, StatusTone.neutral, 'Too few credits either way');
    return RowGroup(
      title: 'Merit scholarship',
      children: [
        ListRow(
          leading: Icon(icon, size: 22, color: context.palette.tone(tone).ink),
          title: title,
          subtitle: 'It takes $need credits in the trimester. You have '
              '${credits(stay.credits)}, and ${credits(leave.credits)} '
              'without this course.',
        ),
      ],
    );
  }
}

/// Until when, and where in UCAM.
class _Where extends ConsumerWidget {
  const _Where();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deadline = ref.watch(withdrawalProvider)?.deadline;
    final days = deadline == null
        ? null
        : daysBetween(ref.watch(todayProvider), deadline);
    return InfoNote(
      tone: days != null && days >= 0 && days <= 3
          ? StatusTone.warning
          : StatusTone.neutral,
      icon: AppIcons.calendar,
      title: switch (days) {
        null => 'The last day to withdraw is not known',
        < 0 => 'The last day to withdraw has passed',
        _ => 'Withdraw by ${deadline!.day} ${monthShort(deadline)}, '
            '${relativeDay(days).toLowerCase()}',
      },
      text: 'You do it in UCAM, under Registration, Course Withdrawal Request. '
          'Open Campus never does it for you. Talk to your advisor first.',
      action: FilledButton.tonalIcon(
        onPressed: () => openUcam(context),
        icon: const Icon(AppIcons.external, size: 18),
        label: const Text('Open UCAM'),
      ),
    );
  }
}

/// The way from a running course to the question whether to stay, as long as it is
/// one.
class WithdrawLink extends ConsumerWidget {
  final String code;
  final String? title;
  const WithdrawLink({super.key, required this.code, this.title});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canWithdrawProvider)) return const SizedBox();
    final deadline = ref.watch(withdrawalProvider)!.deadline;
    return RowGroup(children: [
      ListRow(
        leading: const ShapeIcon(AppIcons.withdraw, size: 44),
        title: 'Withdraw or stay?',
        subtitle: deadline == null
            ? 'What each one means for your GPA and your money'
            : 'You can withdraw until ${deadline.day} ${monthShort(deadline)}',
        onTap: () => context.push(WithdrawPage(code: code, title: title)),
      ),
    ]);
  }
}
