import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/bill_model.dart';
import '../finance/fee_sum.dart';
import 'gpa_state.dart';
import 'retakes_page.dart';
import 'to_graduate.dart';
import 'tuition_parts.dart';

/// What the rest of the degree will cost after this trimester.
class UntilGraduation extends StatelessWidget {
  final BillData bill;
  const UntilGraduation(this.bill, {super.key});

  @override
  Widget build(BuildContext context) => ResourceView(
        provider: courseHistoryProvider,
        loadingLabel: 'Loading your courses…',
        errorTitle: 'Couldn’t load your courses',
        builder: (_) => _Rest(bill),
      );
}

class _Rest extends ConsumerWidget {
  final BillData bill;
  const _Rest(this.bill);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rest = ref.watch(toGraduateProvider);
    if (rest == null) {
      return const EmptyState(
        icon: AppIcons.tuitionTool,
        title: 'Not known yet',
        message: 'UCAM doesn’t say how many credits you have completed and '
            'how many your degree takes.',
      );
    }
    if (rest.terms == 0) {
      return const EmptyState(
        icon: AppIcons.success,
        title: 'No credits left after this trimester',
        message: 'If you pass everything you are taking now, there is no '
            'more tuition to pay for your degree.',
      );
    }
    final cost = rest.cost;
    final options = ref.watch(retakeOptionsProvider);
    final picked = ref.watch(pickedRetakesProvider);
    final chosen = options.where((o) => picked.containsKey(o.key)).length;
    final last = termName(rest.lastTerm ?? -1);
    final terms = _count(rest.terms, 'trimester');

    final total = Reveal(
      child: Panel(
        colors: context.palette.tone(StatusTone.accent),
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatBlock(
              label: 'Until you graduate',
              value: bdt(cost.total),
              numeric: cost.total,
              format: bdt,
              large: true,
              note: 'After this trimester',
            ),
            const SizedBox(height: Spacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: StatBlock(
                    label: 'Trimesters left',
                    value: '${rest.terms}',
                    note: last == null ? null : 'The last one is $last',
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: StatBlock(
                    label: 'Credits left',
                    value: credits(rest.creditsLeft + rest.retakeCredits),
                    note: rest.retakeCredits > 0
                        ? '${credits(rest.retakeCredits)} of them retakes'
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    final details = Section(
      title: 'How it adds up',
      child: Panel(
        child: FeeSum(
          rows: [
            ('Courses', cost.tuition),
            ('Trimester fees, $terms', cost.trimesterFee),
            if (cost.retakeDiscount > 0)
              ('Retake discount', -cost.retakeDiscount),
            if (cost.waived > 0) ('Waiver', -cost.waived),
          ],
          label: 'In total',
          total: cost.total,
        ),
      ),
    );
    final wide = Breakpoints.isExpanded(context);

    return TwoColumn(
      sideWidth: 400,
      side: wide ? Stacked(children: [total, details]) : details,
      main: Stacked(children: [
        if (!wide) total,
        Reveal(
          index: 1,
          child: RowGroup(title: 'Your pace', children: [
            CreditStepper(
              title: 'Credits each trimester',
              subtitle: rest.byOrder > rest.byCredits
                  ? 'Enough for ${_count(rest.byCredits, 'trimester')}, but '
                      'some courses wait for others, so it takes '
                      '${rest.byOrder}'
                  : 'Fewer trimesters mean fewer trimester fees',
              value: rest.perTerm,
              least: leastPace,
              most: mostPace,
              onChanged: (v) => ref.read(chosenPaceProvider.notifier).state = v,
            ),
          ]),
        ),
        const Reveal(index: 2, child: WaiverChoice()),
        if (options.isNotEmpty)
          Reveal(
            index: 3,
            child: RowGroup(title: 'Retakes', children: [
              ListRow(
                title: chosen == 0
                    ? 'No retakes chosen'
                    : _count(chosen, 'retake'),
                subtitle: chosen == 0
                    ? 'Choose some to see what they add'
                    : 'As you chose them for your CGPA',
                onTap: () => context.push(const RetakesPage()),
              ),
            ]),
          ),
        Reveal(
          index: 4,
          child: InfoNote(
            title: 'What this counts on',
            text: [
              'You pass everything from now on, take no trimester off, and '
                  'prices stay as they are.',
              'This trimester’s bill isn’t in it.',
              if (cost.waived > 0 && ref.watch(degreeMapProvider) == null)
                'UCAM doesn’t say how much of the rest is the final project, '
                    'which a waiver doesn’t cover, so it will be a bit more.',
            ].join(' '),
          ),
        ),
        Reveal(index: 5, child: PriceSource(bill)),
      ]),
    );
  }

  static String _count(int n, String what) => '$n $what${n == 1 ? '' : 's'}';
}
