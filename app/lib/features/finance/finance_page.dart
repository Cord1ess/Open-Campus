import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/installments.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/open_ucam.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../profile/profile_button.dart';
import 'bill_history.dart';
import 'bill_model.dart';
import 'bill_rows.dart';

/// What the student owes and by when, and everything billed and paid so far.
class FinancePage extends ConsumerStatefulWidget {
  const FinancePage({super.key});

  @override
  ConsumerState<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends ConsumerState<FinancePage> {
  bool _history = false;

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Finance',
        actions: const [ProfileButton()],
        onRefresh: () => ref.refreshAll([billProvider]),
        tabs: SegmentedControl<bool>(
          value: _history,
          onChanged: (v) => setState(() => _history = v),
          options: const [
            SegmentOption(false, 'Overview'),
            SegmentOption(true, 'History'),
          ],
        ),
        body: ResourceView(
          provider: billProvider,
          loadingLabel: 'Loading your bill…',
          errorTitle: 'Couldn’t load your bill',
          builder: (bill) => _history ? BillHistory(bill) : _Overview(bill),
        ),
      );
}

class _Overview extends StatelessWidget {
  final BillData bill;
  const _Overview(this.bill);

  @override
  Widget build(BuildContext context) {
    final term = bill.currentTrimester;
    final items = [
      for (final i in bill.items)
        if (term != null && i.trimester?.trim() == term && !i.isPayment) i,
    ];
    final sums = BillSums(items);

    return TwoColumn(
      main: Stacked(
        children: [
          Reveal(child: _Balance(bill)),
          if (sums.billed > 0) Reveal(index: 1, child: _Installments(sums)),
          if (items.isNotEmpty)
            Reveal(
              index: 2,
              child: RowGroup(
                title: '${termLabel(term!)} fees',
                trailing: Text(bdt(sums.billed - sums.waived)),
                children: [for (final i in items) BillRow(i)],
              ),
            ),
        ],
      ),
      side: Stacked(
        children: [
          Reveal(index: 1, child: _Totals(bill)),
          if (bill.paymentMethods.isNotEmpty)
            Reveal(index: 2, child: _PaymentMethods(bill.paymentMethods)),
        ],
      ),
    );
  }
}

/// The figure the page is about, and the way to pay it.
class _Balance extends StatelessWidget {
  final BillData bill;
  const _Balance(this.bill);

  @override
  Widget build(BuildContext context) {
    final balance = bill.balance ?? 0;
    final due = bill.hasDue;
    final colors =
        context.palette.tone(due ? StatusTone.accent : StatusTone.success);
    final ink = colors.onCard;
    final figure = context.text.displaySmall
        ?.copyWith(color: ink, fontFeatures: tabularFigures);
    return Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Spacing.lg,
        runSpacing: Spacing.lg,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  due
                      ? 'To pay'
                      : (balance < 0 ? 'Paid in advance' : 'Balance'),
                  style: context.text.labelLarge?.copyWith(color: ink)),
              if (balance == 0)
                Text('All paid', style: figure)
              else
                CountUp(value: balance.abs(), format: bdt, style: figure),
            ],
          ),
          if (due)
            FilledButton.icon(
              onPressed: () => openUcam(context),
              icon: const Icon(AppIcons.external, size: 18),
              label: const Text('Pay on UCAM'),
            ),
        ],
      ),
    );
  }
}

/// This term's fees in UIU's three instalments, with the dates of the academic
/// calendar.
class _Installments extends ConsumerWidget {
  final BillSums sums;
  const _Installments(this.sums);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Until the ID is known, assume a recent student.
    final admitted = admissionTerm(
        ref.watch(homeProvider.select((s) => s.dataOrNull?.roll)));
    final plan = buildInstallmentPlan(sums.billed,
        is252OrLater: (admitted ?? 252) >= 252);
    final deadlines = {
      for (final d in ref
              .watch(academicCalendarProvider)
              .dataOrNull
              ?.defaultCalendar
              ?.installmentDeadlines ??
          const [])
        d.ordinal: d.deadline,
    };
    final today = ref.watch(todayProvider);
    final next = plan.installments
        .where((i) => switch (deadlines[i.number]) {
              final d? => daysBetween(today, d) >= 0,
              null => false,
            })
        .firstOrNull
        ?.number;

    return Section(
      title: 'Installments',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            children: [
              for (final i in plan.installments)
                ListRow(
                  leading:
                      _Share(i.cumulativePercent, active: i.number == next),
                  title: switch (deadlines[i.number]) {
                    final d? => 'By ${d.day} ${monthShort(d)}',
                    null => '${const ['1st', '2nd', '3rd'][i.number - 1]} '
                        'installment',
                  },
                  subtitle: i.number == next
                      ? 'Next · ${relativeDay(daysBetween(today, deadlines[next]!))}'
                      : deadlines[i.number] == null
                          ? 'Date not announced'
                          : daysBetween(today, deadlines[i.number]!) < 0
                              ? 'Passed'
                              : null,
                  trailing: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(bdt(i.cumulativeAmount),
                          style: context.text.titleSmall
                              ?.copyWith(fontFeatures: tabularFigures)),
                      Text('in total', style: context.text.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.xs, Spacing.sm, Spacing.xs, 0),
            child: Text(
              [
                'Missing a date costs ${bdt(plan.finePerMiss)}.',
                if (plan.registrationPayment > 0)
                  'The ${bdt(plan.registrationPayment)} paid at registration '
                      'counts.',
                if (sums.waived > 0) 'Shares are of the fees before waivers.',
              ].join(' '),
              style: context.text.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// How much of the fee has to be paid by a date, as a filling circle.
class _Share extends StatelessWidget {
  final double percent;
  final bool active;
  const _Share(this.percent, {required this.active});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return SizedBox.square(
      dimension: 44,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: percent / 100,
            strokeWidth: 4,
            strokeCap: StrokeCap.round,
            color: active ? scheme.primary : scheme.outline,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
          Center(
            child: Text('${percent.round()}%',
                textScaler: TextScaler.noScaling,
                style: context.text.labelSmall
                    ?.copyWith(fontFeatures: tabularFigures)),
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  final BillData bill;
  const _Totals(this.bill);

  @override
  Widget build(BuildContext context) => Section(
        title: 'Since you started',
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatBlock(
                label: 'Total paid',
                value: bdt(bill.totalPaid),
                secretId: bill.totalPaid == null ? null : Secrets.totalPaid,
              ),
              const SizedBox(height: Spacing.sm),
              KeyValueRow(label: 'Billed', value: bdt(bill.totalBilled)),
              if ((bill.waived ?? 0) > 0)
                KeyValueRow(
                    label: 'Waived',
                    value: bdt(bill.waived),
                    valueColor: context.palette.tone(StatusTone.success).ink),
            ],
          ),
        ),
      );
}

class _PaymentMethods extends StatelessWidget {
  final List<PaymentMethod> methods;
  const _PaymentMethods(this.methods);

  @override
  Widget build(BuildContext context) => Section(
        title: 'Ways to pay',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [for (final m in methods) StatusBadge(m.name)],
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              'You pay on UCAM’s own page. Open Campus never sees your payment '
              'or card details.',
              style: context.text.bodySmall,
            ),
          ],
        ),
      );
}
