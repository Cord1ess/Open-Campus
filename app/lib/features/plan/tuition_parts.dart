import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../finance/bill_model.dart';
import '../finance/fee_sum.dart';
import 'next_term.dart';

/// The waiver to count on.
class WaiverChoice extends ConsumerWidget {
  const WaiverChoice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Section(
        title: 'Your waiver',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedControl<double>(
              value: ref.watch(waiverProvider),
              onChanged: (v) =>
                  ref.read(chosenWaiverProvider.notifier).state = v,
              options: [
                for (final w in waiverShares)
                  SegmentOption(w, w == 0 ? 'None' : '${(w * 100).round()}%'),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              'It covers new courses, not retakes, the final project or '
              'the trimester fee. UIU decides it again every trimester.',
              style: context.text.bodySmall,
            ),
          ],
        ),
      );
}

/// Where the prices are from.
class PriceSource extends StatelessWidget {
  final BillData bill;
  const PriceSource(this.bill, {super.key});

  @override
  Widget build(BuildContext context) {
    final fees = bill.pricedFees;
    final (:perCredit, :trimesterFee) = pricesOf(bill);
    return Text(
      fees == null
          ? 'With UIU’s usual ${bdt(perCredit)} per credit. Your own '
              'price shows after your first bill.'
          : '${bdt(perCredit)} per credit and ${bdt(trimesterFee)} '
              'trimester fee, from your ${termLabel(fees.term)} bill.',
      style: context.text.bodySmall,
    );
  }
}

class CreditStepper extends StatelessWidget {
  final String title;
  final String? subtitle;
  final double value, least, most;
  final ValueChanged<double> onChanged;
  const CreditStepper({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.least = 1,
    this.most = 24,
  });

  @override
  Widget build(BuildContext context) => ListRow(
        title: title,
        subtitle: subtitle,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(AppIcons.remove, size: 18),
              tooltip: 'Fewer credits',
              onPressed: value > least ? () => onChanged(value - 1) : null,
            ),
            Text(credits(value),
                style: context.text.titleMedium
                    ?.copyWith(fontFeatures: tabularFigures)),
            IconButton(
              icon: const Icon(AppIcons.add, size: 18),
              tooltip: 'More credits',
              onPressed: value < most ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      );
}
