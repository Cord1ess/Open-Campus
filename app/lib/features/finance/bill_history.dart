import 'package:flutter/material.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'bill_model.dart';
import 'bill_rows.dart';

/// Every bill, waiver and payment, by trimester, newest first.
class BillHistory extends StatelessWidget {
  final BillData bill;
  const BillHistory(this.bill, {super.key});

  @override
  Widget build(BuildContext context) {
    final terms = [
      for (final e in bill.statementByTrimester.entries)
        (
          name: termLabel(e.key),
          items: e.value,
          sums: BillSums(e.value),
          open: bill.openByTrimester[e.key]!,
        ),
    ];
    if (terms.isEmpty) {
      return const EmptyState(
          icon: AppIcons.payments, title: 'No transactions yet');
    }
    final oldestFirst = terms.reversed.toList();

    final statement = RowGroup(
      title: 'Statement',
      children: [
        for (final (i, t) in terms.indexed)
          ExpandRow(
            key: ValueKey(t.name),
            initiallyOpen: i == 0,
            title: t.name,
            // What was paid in between may be for an earlier trimester, so it is
            // only in the rows.
            subtitle: t.sums.billed == 0
                ? 'Paid ${bdt(t.sums.paid)}'
                : [
                    'Billed ${bdt(t.sums.billed)}',
                    if (t.sums.waived > 0) 'waived ${bdt(t.sums.waived)}',
                  ].join(' · '),
            trailing: t.open >= 1
                ? StatusBadge('${bdt(t.open)} open', tone: StatusTone.warning)
                : t.sums.billed > 0
                    ? const StatusBadge('Paid', tone: StatusTone.success)
                    : null,
            child: Material(
              color: context.palette.canvas,
              borderRadius: BorderRadius.circular(Radii.md),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final item in t.items) BillRow(item, dated: true)
                ],
              ),
            ),
          ),
      ],
    );
    if (terms.length < 2) return Reveal(child: statement);

    return TwoColumn(
      sideOnTop: true,
      sideWidth: 420,
      side: Reveal(
        child: Section(
          title: 'By trimester',
          child: Panel(
            child: TrendChart(
              bars: true,
              format: bdtCompact,
              labels: [for (final t in oldestFirst) t.name],
              series: [
                ChartSeries(
                  name: 'Billed, less waivers',
                  color: context.scheme.primary,
                  values: [
                    for (final t in oldestFirst) t.sums.billed - t.sums.waived
                  ],
                ),
                ChartSeries(
                  name: 'Paid',
                  color: context.palette.tone(StatusTone.success).ink,
                  values: [for (final t in oldestFirst) t.sums.paid],
                ),
              ],
            ),
          ),
        ),
      ),
      main: Reveal(index: 1, child: statement),
    );
  }
}
