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
          builder: (bill) => _history ? BillHistory(bill) : _Overview(bill),
        ),
      );
}

class _Overview extends ConsumerWidget {
  final BillData bill;
  const _Overview(this.bill);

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
          Reveal(index: 2, child: _Totals(bill)),
          if (bill.paymentMethods.isNotEmpty)
            Reveal(index: 3, child: _PaymentMethods(bill.paymentMethods)),
        ],
      ),
    );
  }
}

String _day(DateTime d) => '${d.day} ${monthShort(d)}';

/// The figure the page is about: what to pay next and until when.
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
                      ? 'Pay by ${_day(next.date!)}'
                      : due
                          ? 'To pay'
                          : (balance < 0 ? 'Paid in advance' : 'Balance'),
                  style: context.text.labelLarge?.copyWith(color: ink)),
              if (balance == 0)
                Text('All paid', style: figure)
              else
                CountUp(value: amount, format: bdt, style: figure),
              if (next != null)
                Text(
                  [
                    relativeDay(daysBetween(plan!.today, next.date!)),
                    if (balance - amount >= 1)
                      '${bdt(balance - amount)} more after that',
                  ].join(' · '),
                  style: context.text.bodyMedium?.copyWith(color: ink),
                ),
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

/// UIU's payment dates and what is left to pay for each.
class _Installments extends StatelessWidget {
  final PaymentPlan plan;
  const _Installments(this.plan);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            title: 'Installments',
            children: [
              for (final i in plan.installments)
                InstallmentRow(
                  i,
                  title: i.date == null ? i.name : 'By ${_day(i.date!)}',
                  subtitle: i.number == 0
                      ? 'Before the installments'
                      : '${(i.share * 100).round()}% of your fees',
                  past: plan.isPast(i),
                  active: i == plan.next,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.xs, Spacing.sm, Spacing.xs, 0),
            child: Text(
                'What you already paid is taken off. UIU fines '
                '${bdt(missedDateFine)} for a missed date.',
                style: context.text.bodySmall),
          ),
        ],
      );
}

/// A payment date with its share as a filling circle.
class InstallmentRow extends StatelessWidget {
  final Installment installment;
  final String title;
  final String? subtitle;
  final bool past;
  final bool active;
  const InstallmentRow(
    this.installment, {
    super.key,
    required this.title,
    this.subtitle,
    this.past = false,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final i = installment;
    final green = context.palette.tone(StatusTone.success);
    return ListRow(
      leading: i.left <= 0
          ? SizedBox.square(
              dimension: 44, child: Icon(AppIcons.check, color: green.ink))
          : _Share(i.share, active: active),
      title: title,
      subtitle: subtitle,
      trailing: i.left <= 0
          ? const StatusBadge('Paid', tone: StatusTone.success)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(bdt(i.part),
                    style: context.text.titleSmall
                        ?.copyWith(fontFeatures: tabularFigures)),
                Text(past ? 'still open' : 'to pay',
                    style: context.text.bodySmall),
              ],
            ),
    );
  }
}

/// How much of the fees is due by a date, as a filling circle.
class _Share extends StatelessWidget {
  final double share;
  final bool active;
  const _Share(this.share, {required this.active});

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
