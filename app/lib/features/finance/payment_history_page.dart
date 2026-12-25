import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'bill_model.dart';
import 'bill_totals.dart';

/// Payment History — totals, a billed/paid/waived chart by trimester, then
/// every trimester (newest first) as one date-descending statement of bills
/// and payments, with the term's subtotals.
class PaymentHistoryPage extends ConsumerWidget {
  const PaymentHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      title: 'Payment History',
      onRefresh: () => ref.refreshAll([billProvider]),
      body: ResourceView(
        provider: billProvider,
        loadingLabel: 'Loading your statement…',
        builder: _Content.new,
      ),
    );
  }
}

({double billed, double paid, double waived}) _totals(List<BillItem> items) {
  // Sum by kind so adjustments (waivers) aren't miscounted as charges.
  var billed = 0.0, paid = 0.0, waived = 0.0;
  for (final i in items) {
    switch (i.kind) {
      case BillKind.charge:
        billed += i.amount ?? 0;
      case BillKind.payment:
        paid += (i.payment ?? 0).abs();
      case BillKind.adjustment:
        waived += i.waiver;
    }
  }
  return (billed: billed, paid: paid, waived: waived);
}

class _Content extends StatelessWidget {
  final BillData d;
  const _Content(this.d);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (d.items.isEmpty) {
      return const EmptyState(
          icon: AppIcons.payments, title: 'No transactions yet');
    }
    // Newest term first; within a term one date-descending stream of bills and
    // payments. Payments carry no term and are assigned to the trimester they
    // chronologically follow (see BillData.statementByTrimester).
    final groups = d.statementByTrimester.entries.toList();
    final oldestFirst = groups.reversed.toList();
    final perTerm = [for (final e in oldestFirst) _totals(e.value)];

    return Stacked(children: [
      Reveal(child: BillTotals(d)),
      if (oldestFirst.length >= 2)
        Reveal(
          index: 1,
          child: Section(
            title: 'By trimester',
            child: Panel(
              child: TrendChart(
                initialMode: ChartMode.bars,
                format: bdtCompact,
                labels: [for (final e in oldestFirst) stripTermCode(e.key)],
                series: [
                  ChartSeries(
                      name: 'Billed',
                      color: p.accent,
                      values: [for (final t in perTerm) t.billed]),
                  ChartSeries(
                      name: 'Paid',
                      color: p.successInk,
                      values: [for (final t in perTerm) t.paid]),
                  ChartSeries(
                      name: 'Waived',
                      color: p.infoInk,
                      values: [for (final t in perTerm) t.waived]),
                ],
              ),
            ),
          ),
        ),
      LazyGrid(
        spacing: Spacing.xl,
        runSpacing: Spacing.xl,
        itemCount: groups.length,
        itemBuilder: (_, i) => Reveal(
          index: Reveal.firstScreen(i, after: 2),
          child: _TrimesterStatement(
              trimester: groups[i].key, items: groups[i].value),
        ),
      ),
    ]);
  }
}

/// One trimester's statement with its net status and subtotals.
class _TrimesterStatement extends StatelessWidget {
  final String trimester;
  final List<BillItem> items; // already date-descending (newest first)
  const _TrimesterStatement({required this.trimester, required this.items});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = _totals(items);
    // Net still owed this term: charges minus waivers minus payments.
    final net = t.billed - t.waived - t.paid;

    return RowGroup(
      title: stripTermCode(trimester),
      trailing: net.abs() >= 1
          ? (net > 0
              ? StatusBadge('Due ${bdt(net)}', tone: StatusTone.warning)
              : const StatusBadge('Settled', tone: StatusTone.success))
          : null,
      children: [
        for (final it in items) _TxnLine(item: it),
        // Subtotals: billed / waived (only if any) / paid.
        Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Spacing.lg + 4, vertical: Spacing.sm),
          child: StatStrip(bordered: false, items: [
            StatBlock(label: 'Billed', value: bdt(t.billed)),
            if (t.waived > 0)
              StatBlock(
                  label: 'Waived',
                  value: '−${bdt(t.waived)}',
                  valueColor: p.infoInk),
            StatBlock(
                label: 'Paid',
                value: '+${bdt(t.paid)}',
                valueColor: p.successInk),
          ]),
        ),
      ],
    );
  }
}

/// A single statement row: a charge, a payment, or a waiver. Course charges
/// show the course title with its code underneath.
class _TxnLine extends StatelessWidget {
  final BillItem item;
  const _TxnLine({required this.item});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final p = context.palette;
    final kind = item.kind;

    final (Color color, String title, String amount, IconData icon, Hue hue) =
        switch (kind) {
      BillKind.payment => (
          p.successInk,
          item.feeType ?? 'Payment',
          '+${bdt((item.payment ?? 0).abs())}',
          AppIcons.payments,
          Hue.mint,
        ),
      BillKind.adjustment => (
          p.infoInk,
          item.feeType ?? item.courseCode ?? 'Waiver',
          '−${bdt(item.waiver)}',
          AppIcons.waiver,
          Hue.sky,
        ),
      BillKind.charge => (
          scheme.onSurface,
          item.courseCode ?? item.feeType ?? 'Charge',
          (item.amount ?? 0) != 0 ? bdt(item.amount) : '—',
          item.courseCode != null ? AppIcons.course : AppIcons.dues,
          Hue.peach,
        ),
    };

    final date = item.date?.trim();
    final remark = item.remark?.trim();
    final isCourse = kind == BillKind.charge && item.courseCode != null;
    final extraParts = <String>[
      if (isCourse && item.feeType != null && item.feeType != item.courseCode)
        item.feeType!,
      if (date != null && date.isNotEmpty) date,
      if (remark != null && remark.isNotEmpty) remark,
    ];
    final titleStyle =
        context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500);

    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg + 4, vertical: Spacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconTile(icon, hue: hue, size: 40),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: isCourse
                ? CourseName(
                    code: item.courseCode!,
                    extra: extraParts.join(' · '),
                    titleStyle: titleStyle,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle),
                      if (extraParts.isNotEmpty)
                        Text(extraParts.join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall),
                    ],
                  ),
          ),
          const SizedBox(width: Spacing.md),
          Text(amount,
              style: context.text.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabularFigures)),
        ],
      ),
    );
  }
}
