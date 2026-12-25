import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/installments.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'bill_model.dart';
import 'bill_totals.dart';
import 'payment_history_page.dart';

/// Balance & Dues: the live balance, totals, and the current term's
/// installment plan. Transaction history lives on Payment History.
/// Data from /student/bill.
class BillPage extends ConsumerWidget {
  const BillPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      title: 'Balance & Dues',
      onRefresh: () => ref.refreshAll([billProvider]),
      body: ResourceView(
        provider: billProvider,
        loadingLabel: 'Loading your balance…',
        builder: _Content.new,
      ),
    );
  }
}

class _Content extends StatelessWidget {
  final BillData d;
  const _Content(this.d);

  @override
  Widget build(BuildContext context) {
    // Current-term tuition + trimester fee = the CHARGE rows of the most recent
    // trimester (not payments, not waiver adjustments).
    final currentTerm = d.currentTrimester;
    final currentFee = currentTerm == null
        ? 0.0
        : d.items
            .where((i) =>
                i.kind == BillKind.charge && i.trimester?.trim() == currentTerm)
            .fold<double>(0, (sum, i) => sum + (i.amount ?? 0));

    final leftItems = <Widget>[
      _BalanceHero(d),
      BillTotals(d),
      if (currentFee > 0)
        _InstallmentSection(fee: currentFee, term: currentTerm),
    ];
    final rightItems = <Widget>[
      if (d.paymentMethods.isNotEmpty) _PaymentMethodsSection(d.paymentMethods),
      const _HistoryLink(),
    ];

    return TwoColumn(
      ratio: 0.58,
      spacing: Spacing.xl,
      left: Stacked(children: [
        for (var i = 0; i < leftItems.length; i++)
          Reveal(index: i, child: leftItems[i]),
      ]),
      right: Stacked(children: [
        for (var i = 0; i < rightItems.length; i++)
          Reveal(index: leftItems.length + i, child: rightItems[i]),
      ]),
    );
  }
}

/// The focal block: the amount due (lemon) or a clear balance (mint), with an
/// idly turning Expressive shape.
class _BalanceHero extends StatelessWidget {
  final BillData d;
  const _BalanceHero(this.d);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasDue = d.hasDue;
    final balance = d.balance ?? 0;
    final figureStyle = context.text.displaySmall
        ?.copyWith(color: p.onContainer, fontFeatures: tabularFigures);

    return Panel(
      hue: hasDue ? Hue.lemon : Hue.mint,
      radius: Radii.xl,
      padding: EdgeInsets.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 168),
        child: Stack(
          children: [
            Positioned(
              right: -22,
              top: -22,
              child: SpinningShape(
                size: 132,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.xl, Spacing.xl, Spacing.xxl * 2, Spacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(hasDue ? AppIcons.warning : AppIcons.success,
                          size: 18, color: p.onContainer),
                      const SizedBox(width: Spacing.sm),
                      Flexible(
                        child: Text(hasDue ? 'Amount due' : 'Current balance',
                            style: context.text.labelLarge?.copyWith(
                                color: p.onContainer.withValues(alpha: 0.8))),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: hasDue
                        ? CountUp(
                            value: balance, format: bdt, style: figureStyle)
                        : Text('Clear', style: figureStyle),
                  ),
                  if (!hasDue && balance < 0) ...[
                    const SizedBox(height: Spacing.xs),
                    Text('${bdt(balance, signed: true)} advance',
                        style: context.text.bodyMedium
                            ?.copyWith(color: p.onContainer)),
                  ],
                  const SizedBox(height: Spacing.md),
                  StatusBadge(
                    hasDue ? 'Pay on UCAM before the deadline' : 'Nothing owed',
                    onColored: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Installment breakdown for the current term's tuition + trimester fee
/// (40/70/100 with a ৳500 fine each; +৳20k registration for 252+ students).
class _InstallmentSection extends ConsumerWidget {
  final double fee;
  final String? term;
  const _InstallmentSection({required this.fee, this.term});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Until the ID is known, assume a recent student.
    final admitted = admissionTerm(
        ref.watch(homeProvider.select((s) => s.dataOrNull?.roll)));
    final plan =
        buildInstallmentPlan(fee, is252OrLater: (admitted ?? 252) >= 252);
    return Section(
      title: 'Installment plan',
      trailing: term != null ? Text(term!) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tuition + trimester fee: ${bdt(fee)}',
              style: context.text.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w500)),
          if (plan.registrationPayment > 0)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xxs),
              child: Text(
                  'Includes ${bdt(plan.registrationPayment)} paid at registration',
                  style: context.text.bodySmall),
            ),
          const SizedBox(height: Spacing.md),
          RowGroup(
            children: [
              for (final inst in plan.installments) _InstallmentRow(inst),
            ],
          ),
          const SizedBox(height: Spacing.md),
          const InfoNote(
            tone: StatusTone.warning,
            icon: AppIcons.warning,
            text: 'A ৳500 fine applies per installment missed by its deadline. '
                'Dates are set by UCAM each term.',
          ),
        ],
      ),
    );
  }
}

class _InstallmentRow extends StatelessWidget {
  final Installment inst;
  const _InstallmentRow(this.inst);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ordinal = ['1st', '2nd', '3rd'][inst.number - 1];
    final when = inst.dateLabel != null
        ? ' · by ${inst.dateLabel}'
        : ' · date set by UCAM';
    const hues = [Hue.lemon, Hue.peach, Hue.mint];
    return ListRow(
      leading: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.container(hues[(inst.number - 1) % hues.length]),
          borderRadius: BorderRadius.circular(Radii.sm + 2),
        ),
        child: Text('${inst.cumulativePercent.toStringAsFixed(0)}%',
            style: context.text.labelMedium?.copyWith(
                color: p.onContainer,
                fontWeight: FontWeight.w700,
                fontFeatures: tabularFigures)),
      ),
      title: '$ordinal installment',
      subtitle: 'Pay up to ${bdt(inst.cumulativeAmount)} total$when',
      subtitleLines: 2,
      value: inst.thisInstallment > 0 ? '+${bdt(inst.thisInstallment)}' : null,
      chevron: false,
    );
  }
}

/// The online-payment methods UCAM accepts — informational only; paying happens
/// on UCAM's own payment page.
class _PaymentMethodsSection extends StatelessWidget {
  final List<PaymentMethod> methods;
  const _PaymentMethodsSection(this.methods);

  @override
  Widget build(BuildContext context) {
    return Section(
      title: 'Pay online',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('UCAM accepts these payment methods:',
              style: context.text.bodySmall),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final m in methods) StatusBadge(m.name, outlined: true),
            ],
          ),
          const SizedBox(height: Spacing.md),
          Text(
            'To pay, open the payment page on UCAM. Open Campus never handles '
            'your payment or card details.',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Link to the separate Payment History page.
class _HistoryLink extends StatelessWidget {
  const _HistoryLink();

  @override
  Widget build(BuildContext context) {
    return RowGroup(
      children: [
        ListRow(
          icon: AppIcons.payments,
          hue: Hue.sky,
          title: 'Payment history',
          subtitle: 'All bills and payments, by trimester',
          onTap: () => context.push(const PaymentHistoryPage()),
        ),
      ],
    );
  }
}
