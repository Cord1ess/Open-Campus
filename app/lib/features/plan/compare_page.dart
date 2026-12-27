import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'retakes_page.dart';

/// Up to three plans side by side: other grades this trimester, other retakes.
class ComparePage extends ConsumerStatefulWidget {
  const ComparePage({super.key});

  @override
  ConsumerState<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends ConsumerState<ComparePage> {
  @override
  void initState() {
    super.initState();
    ref.ensureLoaded([billProvider]);
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Compare plans',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) => const _Plans(),
        ),
      );
}

String _planName(int i) => 'Plan ${'ABC'[i]}';

class _Plans extends ConsumerWidget {
  const _Plans();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(comparedPlansProvider);
    final running = ref.watch(runningCoursesProvider);
    final expected = ref.watch(runningGradesProvider);
    final wanted = {
      ...ref.watch(pickedRetakesProvider).keys,
      for (final p in plans) ...p.retakes.keys,
    };
    final retakes = [
      for (final o in ref.watch(retakeOptionsProvider))
        if (wanted.contains(o.key)) o,
    ];
    return TwoColumn(
      sideWidth: 440,
      sideOnTop: true,
      side: const Reveal(child: _Results()),
      main: Stacked(children: [
        if (running.isNotEmpty)
          Reveal(
            index: 1,
            child: RowGroup(
              title: 'This trimester',
              children: [
                for (final c in running)
                  _GradesRow(
                    code: c.course.courseCode!,
                    title: c.course.courseName,
                    grades: [for (final p in plans) p.gradeOf(c.key, expected)],
                    onChanged: (i, v) =>
                        ref.changePlan(i, plans[i].withGrade(c.key, v)),
                  ),
              ],
            ),
          ),
        Reveal(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RowGroup(
                title: 'Retakes',
                trailing: retakes.isEmpty
                    ? null
                    : const Text('A dash is not taking it again'),
                children: [
                  for (final o in retakes)
                    _GradesRow(
                      code: o.course.courseCode!,
                      title: o.course.courseName,
                      extra:
                          'you got ${o.course.grade ?? letterOf(o.course.point!)}',
                      grades: [for (final p in plans) p.retakes[o.key]],
                      onChanged: (i, v) =>
                          ref.changePlan(i, plans[i].withRetake(o.key, v)),
                    ),
                  ListRow(
                    icon: AppIcons.addTo,
                    title: 'Choose retakes',
                    subtitle: 'They then appear here',
                    onTap: () => context.push(const RetakesPage()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// What the plans come to, a column each.
class _Results extends ConsumerWidget {
  const _Results();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette.tone(StatusTone.accent);
    final results = ref.watch(planResultsProvider);
    final perCredit = ref.watch(perCreditProvider);
    final shown = ref.watch(revealedSecretsProvider
        .select((secrets) => secrets.contains(Secrets.cgpa)));
    final first = results.first.cgpa;
    final figure = context.text.titleLarge
        ?.copyWith(color: colors.onCard, fontFeatures: tabularFigures);
    final small = context.text.bodySmall
        ?.copyWith(color: colors.onCard.withValues(alpha: 0.78));

    Widget row(List<Widget> cells) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, cell) in cells.indexed) ...[
              if (i > 0) const SizedBox(width: Spacing.sm),
              Expanded(child: cell),
            ],
          ],
        );
    Widget fitted(Widget child) => FittedBox(
        fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: child);
    List<Widget> figures(String label, List<Widget> cells) => [
          const SizedBox(height: Spacing.lg),
          Text(label, style: small),
          const SizedBox(height: Spacing.xxs),
          row([for (final c in cells) fitted(c)]),
        ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          colors: colors,
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row([
                for (final (i, _) in results.indexed)
                  Text(_planName(i),
                      style: context.text.titleMedium
                          ?.copyWith(color: colors.onCard)),
              ]),
              ...figures('CGPA afterwards', [
                for (final r in results)
                  r.cgpa == null
                      ? Text('—', style: figure)
                      : SecretText(
                          id: Secrets.cgpa,
                          value: r.cgpa!.toStringAsFixed(2),
                          style: figure),
              ]),
              if (shown && first != null)
                row([
                  for (final (i, r) in results.indexed)
                    Text(
                        i == 0 || r.cgpa == null
                            ? ''
                            : '${signed(r.cgpa! - first)} to A',
                        style: small),
                ]),
              ...figures('GPA this trimester', [
                for (final r in results)
                  Text(r.term?.toStringAsFixed(2) ?? '—', style: figure),
              ]),
              ...figures('Retakes cost', [
                for (final r in results)
                  Text(
                      r.paidCredits == 0
                          ? 'None'
                          : bdt(perCredit == null
                              ? null
                              : perCredit * r.paidCredits),
                      style: figure),
              ]),
              row([
                for (final r in results)
                  Text(
                      r.retakenCredits == 0
                          ? ''
                          : '${credits(r.retakenCredits)} credits',
                      style: small),
              ]),
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            if (results.length < maxPlans)
              FilledButton.tonalIcon(
                onPressed: ref.addPlan,
                icon: const Icon(AppIcons.add, size: 20),
                label: Text('Add ${_planName(results.length)}'),
              ),
            if (results.length > 1)
              OutlinedButton.icon(
                onPressed: ref.removeLastPlan,
                icon: const Icon(AppIcons.remove, size: 20),
                label: Text('Remove ${_planName(results.length - 1)}'),
              ),
          ],
        ),
      ],
    );
  }
}

/// A course with its grade in each plan.
class _GradesRow extends StatelessWidget {
  final String code;
  final String? title;
  final String? extra;
  final List<double?> grades;
  final void Function(int plan, double? point) onChanged;
  const _GradesRow({
    required this.code,
    required this.title,
    this.extra,
    required this.grades,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final name = CourseName(code: code, title: title, extra: extra);
    final menus = Row(
      children: [
        for (final (i, grade) in grades.indexed) ...[
          if (i > 0) const SizedBox(width: Spacing.sm),
          Expanded(
            child: ChoiceMenu<double?>(
              label: 'Grade in ${_planName(i)}',
              options: [
                const ChoiceOption(null, '—'),
                for (final g in uiuGrades) ChoiceOption(g.point, g.letter),
              ],
              value: grade,
              onChanged: (v) => onChanged(i, v),
            ),
          ),
        ],
      ],
    );
    return RowFrame(
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 560
            ? Row(children: [
                Expanded(child: name),
                const SizedBox(width: Spacing.lg),
                SizedBox(width: 104.0 * grades.length, child: menus),
              ])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [name, const SizedBox(height: Spacing.sm), menus],
              ),
      ),
    );
  }
}
