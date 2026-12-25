import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/open_ucam.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../plan/tuition_page.dart';
import '../profile/profile_button.dart';
import 'bill_history.dart';
import 'bill_model.dart';
import 'bill_rows.dart';
import 'fee_sum.dart';
import 'payment_plan.dart';

/// What the student owes and by when, and everything billed and paid so far.
class FinancePage extends ConsumerStatefulWidget {
  const FinancePage({super.key});

  @override
  ConsumerState<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends ConsumerState<FinancePage> {
  bool _history = false;

  @override
  void initState() {
    super.initState();
    // Which programme's calendar has the payment dates.
    ref.ensureLoaded([courseHistoryProvider]);
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Finance',
        actions: const [ProfileButton()],
        onRefresh: () =>
            ref.refreshAll([billProvider, academicCalendarProvider]),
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
          builder: (bill) => _history
              ? BillHistory(bill)
              : _Overview(bill,
                  onHistory: () => setState(() => _history = true)),
        ),
      );
}

class _Overview extends ConsumerWidget {
  final BillData bill;
  final VoidCallback onHistory;
  const _Overview(this.bill, {required this.onHistory});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(paymentPlanProvider);
    return TwoColumn(
      main: Stacked(
        children: [
          Reveal(child: _ToPay(bill, plan)),
          if (plan != null) ...[
            Reveal(index: 1, child: _Installments(plan)),
            Reveal(index: 2, child: _Fees(plan)),
          ],
        ],
      ),
      side: Stacked(
        children: [
          Reveal(
            index: 1,
            child: RowGroup(children: [
              ListRow(
                leading: const ShapeIcon(AppIcons.tuitionTool, size: 44),
                title: 'Tuition estimate',
                subtitle: 'What next trimester will cost',
                onTap: () => context.push(const TuitionPage()),
              ),
            ]),
          ),
          if (bill.payments.isNotEmpty)
            Reveal(
              index: 2,
              child: RowGroup(
                title: 'Your last payments',
                trailing: TextButton(
                    onPressed: onHistory, child: const Text('See all')),
                children: [
                  for (final p in bill.payments.take(3)) BillRow(p, dated: true)
                ],
              ),
            ),
          Reveal(index: 3, child: _Totals(bill)),
          if (bill.paymentMethods.isNotEmpty)
            Reveal(index: 4, child: _PaymentMethods(bill.paymentMethods)),
        ],
      ),
    );
  }
}

String _day(DateTime d) => '${d.day} ${monthShort(d)}';

/// The figure the page is about: the least to pay next, and until when.
class _ToPay extends StatelessWidget {
  final BillData bill;
  final PaymentPlan? plan;
  const _ToPay(this.bill, this.plan);

  @override
  Widget build(BuildContext context) {
    final balance = bill.balance ?? 0;
    final due = bill.hasDue;
    final next = plan?.next;
    final amount = next?.left ?? balance.abs();
    final lastDate = plan?.installments.lastOrNull?.date;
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
                  next != null
                      ? 'Pay at least'
                      : due
                          ? 'To pay'
                          : (balance < 0 ? 'Paid in advance' : 'Balance'),
                  style: context.text.labelLarge?.copyWith(color: ink)),
              if (balance == 0)
                Text('All paid', style: figure)
              else
                CountUp(value: amount, format: bdt, style: figure),
              if (next != null) ...[
                Text(
                    'by ${_day(next.date!)} to avoid the '
                    '${bdt(missedDateFine)} fine',
                    style: context.text.titleSmall?.copyWith(color: ink)),
                Text(
                  [
                    relativeDay(daysBetween(plan!.today, next.date!)),
                    if (balance - amount >= 1)
                      '${bdt(balance - amount)} more after that'
                    else
                      'then all is paid',
                  ].join(' · '),
                  style: context.text.bodyMedium?.copyWith(color: ink),
                ),
              ] else if (due && lastDate != null)
                Text('The last date was ${_day(lastDate)}',
                    style: context.text.bodyMedium?.copyWith(color: ink)),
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

/// UIU's payment dates, the least to have paid by each, and how far that is.
class _Installments extends StatelessWidget {
  final PaymentPlan plan;
  const _Installments(this.plan);

  String _need(Installment i) {
    final amount = bdt(i.minimum);
    return switch (i.number) {
      0 => 'At least $amount, before the other dates',
      3 when plan.fees.trimesterFee > 0 =>
        'All $amount, with the trimester fee',
      3 => 'All $amount',
      _ when plan.registration > 0 => 'At least $amount in total, '
          '${bdt(plan.registration)} and ${_percent(i)} of the rest',
      _ => 'At least $amount in total, ${_percent(i)} of your tuition',
    };
  }

  static String _percent(Installment i) => '${(i.share * 100).round()}%';

  @override
  Widget build(BuildContext context) => RowGroup(
        title: 'What to pay by when',
        children: [
          _PaidSoFar(plan),
          for (final i in plan.installments) _row(context, i),
          ExpandRow(
            title: 'How is this worked out?',
            child: Text(_explanation(), style: context.text.bodyMedium),
          ),
        ],
      );

  Widget _row(BuildContext context, Installment i) {
    final done = i.left <= 0;
    final missed = !done && plan.isPast(i);
    final green = context.palette.tone(StatusTone.success).ink;
    final red = context.palette.tone(StatusTone.danger).ink;
    return ListRow(
      leading: done || missed
          ? SizedBox.square(
              dimension: 44,
              child: Icon(done ? AppIcons.check : AppIcons.warning,
                  color: done ? green : red))
          : ShareRing(i.share, active: i == plan.next),
      title: i.date == null ? i.name : 'By ${_day(i.date!)}',
      subtitle: _need(i),
      trailing: done
          ? const StatusBadge('Paid', tone: StatusTone.success)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(bdt(i.left),
                    style: context.text.titleSmall?.copyWith(
                        color: missed ? red : null,
                        fontFeatures: tabularFigures)),
                Text(missed ? 'missed' : 'left to pay',
                    style: context.text.bodySmall),
              ],
            ),
    );
  }

  String _explanation() {
    final f = plan.fees;
    final example = plan.installments.where((i) => i.number == 2).firstOrNull;
    return [
      if (plan.registration > 0)
        'You pay ${bdt(plan.registration)} at registration. By the three dates '
            'UIU then wants at least 40%, 70% and 100% of what is left of your '
            'tuition and trimester fee.'
      else ...[
        'UIU wants at least 40%, 70% and 100% of your tuition by the three '
            'dates.',
        if (f.netTuition > 0 && example != null)
          'Yours is ${bdt(f.netTuition)}'
              '${f.waived + f.retakeDiscount > 0 ? ' after waivers and discounts' : ''}, '
              'so 70% is ${bdt(f.minimumBy(0.7))}.',
        if (f.trimesterFee > 0)
          'The ${bdt(f.trimesterFee)} trimester fee can wait for the last date.',
      ],
      if (f.other > 0) 'Other fees of ${bdt(f.other)} are due at once.',
      'You can always pay more: it counts for the next date. Each missed date '
          'costs ${bdt(missedDateFine)}.',
    ].join(' ');
  }
}

/// What was paid of the trimester's fees, on a bar with a piece for each date.
class _PaidSoFar extends StatelessWidget {
  final PaymentPlan plan;
  const _PaidSoFar(this.plan);

  @override
  Widget build(BuildContext context) {
    final paid = plan.paid.clamp(0.0, math.max(0.0, plan.billed)).toDouble();
    final dates = plan.installments;
    final green = context.palette.tone(StatusTone.success).ink;
    final pieces = [
      for (final (n, i) in dates.indexed)
        if (i.minimum - (n == 0 ? 0 : dates[n - 1].minimum) case final size
            when size > 0)
          (date: i, from: i.minimum - size, size: size),
    ];
    return GroupItem(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Spacing.md,
              children: [
                Text('Paid so far', style: context.text.titleSmall),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: bdt(paid), style: context.text.titleMedium),
                    TextSpan(text: ' of ${bdt(plan.billed)}'),
                  ]),
                  style: context.text.bodySmall
                      ?.copyWith(fontFeatures: tabularFigures),
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (n, p) in pieces.indexed) ...[
                    if (n > 0) const SizedBox(width: Spacing.xs),
                    Expanded(
                      flex: math.max(1, p.size.round()),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Piece(
                            ((paid - p.from) / p.size).clamp(0.0, 1.0),
                            color: p.date.left <= 0
                                ? green
                                : context.scheme.primary,
                            corners: groupCorners(
                                col: n, cols: pieces.length, outer: Radii.sm),
                          ),
                          const SizedBox(height: Spacing.xs),
                          Text(
                            p.date.date == null
                                ? p.date.name.split(' ').first
                                : _day(p.date.date!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: context.text.labelMedium?.copyWith(
                                color: context.scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A piece of the bar, filling up once.
class _Piece extends StatelessWidget {
  final double value;
  final Color color;
  final BorderRadius corners;
  const _Piece(this.value, {required this.color, required this.corners});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: corners,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion(context) ? value : 0, end: value),
          duration: Motion.spatialTime,
          curve: Motion.settle,
          builder: (context, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: 14,
            color: color,
            backgroundColor: context.scheme.surfaceContainerHighest,
          ),
        ),
      );
}

/// How much is due by a date, as a filling circle.
class ShareRing extends StatelessWidget {
  final double share;
  final bool active;
  const ShareRing(this.share, {super.key, this.active = false});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return SizedBox.square(
      dimension: 44,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: share,
            strokeWidth: 4,
            strokeCap: StrokeCap.round,
            color: active ? scheme.primary : scheme.outline,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
          Center(
            child: Text('${(share * 100).round()}%',
                textScaler: TextScaler.noScaling,
                style: context.text.labelSmall
                    ?.copyWith(fontFeatures: tabularFigures)),
          ),
        ],
      ),
    );
  }
}

/// How the trimester's fees add up to what is left to pay.
class _Fees extends StatelessWidget {
  final PaymentPlan plan;
  const _Fees(this.plan);

  @override
  Widget build(BuildContext context) {
    final f = plan.fees;
    final billed = f.total + f.other;
    final paid = billed - plan.balance;
    return Section(
      title: '${termLabel(f.term)} fees',
      trailing:
          f.perCredit == null ? null : Text('${bdt(f.perCredit)} per credit'),
      child: Panel(
        child: FeeSum(
          rows: [
            if (f.tuition > 0)
              (
                f.credits > 0 ? '${credits(f.credits)} credits' : 'Tuition',
                f.tuition
              ),
            if (f.trimesterFee > 0) ('Trimester fee', f.trimesterFee),
            if (f.other > 0) ('Other fees', f.other),
            if (f.retakeDiscount > 0) ('Retake discount', -f.retakeDiscount),
            if (f.waived > 0) ('Waiver', -f.waived),
            if (paid >= 1) ('Already paid', -paid),
            if (paid <= -1) ('Open from before', -paid),
          ],
          label: plan.balance < 0 ? 'Paid in advance' : 'Left to pay',
          total: plan.balance.abs(),
        ),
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
              StatBlock(label: 'Total paid', value: bdt(bill.totalPaid)),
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
