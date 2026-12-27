import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import 'compare_page.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'next_term.dart';

/// Earlier courses to take again: what each would add to the CGPA and cost.
class RetakesPage extends ConsumerStatefulWidget {
  const RetakesPage({super.key});

  @override
  ConsumerState<RetakesPage> createState() => _RetakesPageState();
}

class _RetakesPageState extends ConsumerState<RetakesPage> {
  @override
  void initState() {
    super.initState();
    // For what a retake costs.
    ref.ensureLoaded([billProvider]);
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Retakes',
        onRefresh: () => ref.refreshAll([courseHistoryProvider, billProvider]),
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) => const _Retakes(),
        ),
      );
}

/// What a credit costs the student. Null until the bill is there.
final perCreditProvider =
    Provider<double?>((ref) => switch (ref.watch(billProvider).dataOrNull) {
          final bill? => pricesOf(bill).perCredit,
          null => null,
        });

class _Retakes extends ConsumerWidget {
  const _Retakes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(retakeOptionsProvider);
    if (options.isEmpty) {
      return const EmptyState(
        icon: AppIcons.success,
        title: 'Nothing to take again',
        message: 'You have no grade below a B, apart from courses you are '
            'taking right now.',
      );
    }
    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: Stacked(gap: Spacing.lg, children: [
        Reveal(child: _Sum(options)),
        const Reveal(
          index: 1,
          child: InfoNote(
            tone: StatusTone.warning,
            icon: AppIcons.warning,
            title: 'The new grade counts, even if it is lower',
            text: 'It takes the place of the old one in your CGPA.',
          ),
        ),
      ]),
      main: Reveal(
        index: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RowGroup(
              title: 'Below a B',
              trailing: const Text('Most for the money first'),
              children: [for (final o in options) _OptionRow(o)],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.xs, Spacing.sm, Spacing.xs, 0),
              child: Text(
                'Filled in with the grade you usually get. The second time you '
                'take a course is half price, later ones are full price, and a '
                'withdrawal counts as a time. Waivers don’t cover retakes. '
                'Check the price with UIU’s accounts office.',
                style: context.text.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The chosen retakes together.
class _Sum extends ConsumerWidget {
  final List<RetakeOption> options;
  const _Sum(this.options);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = ref.watch(pickedRetakesProvider);
    final transcript = ref.watch(transcriptProvider)!;
    final perCredit = ref.watch(perCreditProvider);
    final chosen = [
      for (final o in options)
        if (picked[o.key] case final point?) (o, point),
    ];
    final grades = [for (final (o, point) in chosen) gradeOf(o.course, point)];
    final gain = transcript.gainWith(grades);
    final cost = perCredit == null
        ? null
        : chosen.fold(0.0, (sum, c) => sum + c.$1.cost(perCredit));
    final none = chosen.isEmpty;
    Widget figure(String label, String value, {bool secret = true}) => Expanded(
          child: StatBlock(
              label: label,
              value: none ? '—' : value,
              secretId: none || !secret ? null : Secrets.cgpa),
        );
    return Panel(
      colors: context.palette.tone(StatusTone.accent),
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatBlock(
            label: 'CGPA with these retakes',
            value: none
                ? '—'
                : transcript.cgpaWith(grades)?.toStringAsFixed(2) ?? '—',
            large: true,
            secretId: none ? null : Secrets.cgpa,
            note: none
                ? 'Choose courses to see what they do'
                : '${chosen.length} course${chosen.length == 1 ? '' : 's'}, '
                    '${credits(chosen.fold(0, (sum, c) => sum + c.$1.course.credit!))} '
                    'credits, and no other change',
          ),
          const SizedBox(height: Spacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              figure('Gain', signed(gain)),
              const SizedBox(width: Spacing.md),
              figure('Costs', bdt(cost), secret: false),
              const SizedBox(width: Spacing.md),
              figure(
                  'Per ৳ 10,000',
                  cost == null || cost <= 0
                      ? '—'
                      : signed(gain / cost * 10000)),
            ],
          ),
          const SizedBox(height: Spacing.lg),
          FilledButton.icon(
            onPressed: none ? null : () => context.push(const ComparePage()),
            icon: const Icon(AppIcons.compare, size: 20),
            label: Text(none ? 'Choose courses first' : 'Compare plans'),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends ConsumerWidget {
  final RetakeOption option;
  const _OptionRow(this.option);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = option.course;
    final picked = ref.watch(pickedRetakesProvider)[option.key];
    final on = picked != null;
    final point = picked ?? option.realistic;
    final perCredit = ref.watch(perCreditProvider);
    final transcript = ref.watch(transcriptProvider)!;
    // The hidden CGPA could be worked out from it.
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final gain = transcript.gainWith([gradeOf(c, point)]);
    final retakes = ref.read(pickedRetakesProvider.notifier);
    final old = c.grade ?? letterOf(c.point!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            checked: on,
            child: RowFrame(
              onTap: () => retakes.update((all) => on
                  ? ({...all}..remove(option.key))
                  : {...all, option.key: option.realistic}),
              leading: CheckMark(
                  on: on, colors: ref.courseColors(context, option.key)),
              trailing: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (shown)
                    Text(signed(gain),
                        style: context.text.titleMedium?.copyWith(
                            color: gain >= 0.005
                                ? context.palette.tone(StatusTone.success).ink
                                : null,
                            fontFeatures: tabularFigures)),
                  Text('with ${_article(letterOf(point))}',
                      style: context.text.bodySmall),
                ],
              ),
              child: CourseName(
                code: c.courseCode!,
                title: c.courseName,
                extra: [
                  'you got $old',
                  if (perCredit != null) bdt(option.cost(perCredit)),
                  if (option.isHalfPrice) 'half price',
                ].join(' · '),
              ),
            ),
          ),
        ),
        if (on)
          Padding(
            padding: const EdgeInsets.only(top: groupGap),
            child: RowFrame(
              trailing: ChoiceMenu<double>(
                label: 'Expected grade',
                width: 116,
                options: [
                  for (final g in uiuGrades)
                    ChoiceOption(g.point, g.letter,
                        note: g.point.toStringAsFixed(2)),
                ],
                value: point,
                onChanged: (v) =>
                    retakes.update((all) => {...all, option.key: v}),
              ),
              child: Text(
                  point > c.point!
                      ? 'Grade you expect'
                      : 'Grade you expect. This is not better than your $old.',
                  style: context.text.bodyMedium),
            ),
          ),
      ],
    );
  }

  /// "an A-", "a B".
  static String _article(String letter) =>
      '${letter.startsWith(RegExp('[AF]')) ? 'an' : 'a'} $letter';
}
