import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/bill_model.dart';
import '../finance/fee_sum.dart';
import '../finance/finance_page.dart';
import '../finance/payment_plan.dart';
import 'next_term.dart';

/// What the next trimester will cost: the student's own courses and prices, all
/// from UCAM, so that there is nothing to fill in.
class TuitionPage extends ConsumerStatefulWidget {
  const TuitionPage({super.key});

  @override
  ConsumerState<TuitionPage> createState() => _TuitionPageState();
}

class _TuitionPageState extends ConsumerState<TuitionPage> {
  @override
  void initState() {
    super.initState();
    ref.ensureLoaded([advisingProvider, courseHistoryProvider]);
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Tuition estimate',
        onRefresh: () => ref.refreshAll(
            [billProvider, advisingProvider, courseHistoryProvider]),
        body: ResourceView(
          provider: billProvider,
          loadingLabel: 'Loading your fees…',
          errorTitle: 'Couldn’t load your fees',
          builder: _Estimate.new,
        ),
      );
}

class _Estimate extends ConsumerStatefulWidget {
  final BillData bill;
  const _Estimate(this.bill);

  @override
  ConsumerState<_Estimate> createState() => _EstimateState();
}

class _EstimateState extends ConsumerState<_Estimate> {
  /// Used while UCAM has no courses to choose from.
  double? _credits;

  @override
  Widget build(BuildContext context) {
    final fees = widget.bill.pricedFees;
    final (:perCredit, :trimesterFee) = pricesOf(widget.bill);
    final advising = ref.watch(advisingProvider);
    final next = ref.watch(nextTermProvider);
    final waiver = ref.watch(waiverProvider);
    final credits =
        _credits ?? ((fees?.credits ?? 0) > 0 ? fees!.credits : 12.0);
    final chosen = next.isOpen
        ? ref.watch(nextCostProvider)
        : FeeEstimate.of([FeeCourse(credits)],
            perCredit: perCredit, trimesterFee: trimesterFee, waiver: waiver);

    final picked = {for (final c in ref.watch(pickedCoursesProvider)) c.key};
    Widget row(PlannedCourse c) => MergeSemantics(
          child: Semantics(
            checked: picked.contains(c.key),
            child: RowFrame(
              onTap: () => ref.togglePicked(c),
              trailing: CheckMark(
                  on: picked.contains(c.key),
                  colors: ref.courseColors(context, c.code)),
              child: CourseName(
                code: c.code,
                title: c.title,
                extra: [
                  bdt(c.cost(perCredit)),
                  if (c.priceNote case final note?) note,
                ].join(' · '),
              ),
            ),
          ),
        );
    final mine = next.from(CourseSource.chosen);
    final others = next.from(CourseSource.offered);
    final again = next.from(CourseSource.retake);

    final total = Reveal(child: _Total(chosen));
    final details = chosen == null
        ? const SizedBox()
        : _Details(
            chosen,
            registration: registrationPayment(
                ref.watch(homeProvider.select((s) => s.dataOrNull?.roll))),
          );
    final wide = Breakpoints.isExpanded(context);

    return TwoColumn(
      sideWidth: 400,
      side: wide ? Stacked(children: [total, details]) : details,
      main: Stacked(
        children: [
          if (!wide) total,
          if (advising is ResLoading)
            const LoadingState(label: 'Loading your courses…')
          else if (!next.isOpen)
            Reveal(
              index: 1,
              child: RowGroup(
                title: 'Your credits',
                children: [
                  _CreditStepper(credits,
                      onChanged: (c) => setState(() => _credits = c)),
                ],
              ),
            )
          else ...[
            if (mine.isNotEmpty)
              Reveal(
                index: 1,
                child: RowGroup(
                  title: 'You chose in pre-advising',
                  children: [for (final c in mine) row(c)],
                ),
              ),
            if (others.isNotEmpty)
              Reveal(
                index: 2,
                child: RowGroup(
                  title: mine.isEmpty ? 'Tap what you’ll take' : 'Add a course',
                  children: [for (final c in others) row(c)],
                ),
              ),
            if (again.isNotEmpty)
              Reveal(
                index: 3,
                child: RowGroup(
                  title: 'Take again',
                  children: [for (final c in again) row(c)],
                ),
              ),
          ],
          Reveal(
            index: 3,
            child: Section(
              title: 'Your waiver',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedControl<double>(
                    value: waiver,
                    onChanged: (v) =>
                        ref.read(chosenWaiverProvider.notifier).state = v,
                    options: [
                      for (final w in waiverShares)
                        SegmentOption(
                            w, w == 0 ? 'None' : '${(w * 100).round()}%'),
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
            ),
          ),
          Reveal(
            index: 4,
            child: Text(
              fees == null
                  ? 'With UIU’s usual ${bdt(perCredit)} per credit. Your own '
                      'price shows after your first bill.'
                  : '${bdt(perCredit)} per credit and ${bdt(trimesterFee)} '
                      'trimester fee, from your ${termLabel(fees.term)} bill.',
              style: context.text.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  /// Null until a course is chosen.
  final FeeEstimate? estimate;
  const _Total(this.estimate);

  @override
  Widget build(BuildContext context) => Panel(
        colors: context.palette.tone(StatusTone.accent),
        padding: const EdgeInsets.all(Spacing.xl),
        child: StatBlock(
          label: 'Next trimester will cost',
          value: bdt(estimate?.total),
          numeric: estimate?.total,
          format: bdt,
          large: true,
          note: estimate == null ? 'Choose your courses' : null,
        ),
      );
}

/// How the estimate adds up and when it has to be paid.
class _Details extends StatelessWidget {
  final FeeEstimate estimate;
  final double registration;
  const _Details(this.estimate, {required this.registration});

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    return Stacked(
      children: [
        Section(
          title: 'How it adds up',
          child: Panel(
            child: FeeSum(
              rows: [
                ('Courses', e.tuition),
                ('Trimester fee', e.trimesterFee),
                if (e.retakeDiscount > 0)
                  ('Retake discount', -e.retakeDiscount),
                if (e.waived > 0) ('Waiver', -e.waived),
              ],
              label: 'In total',
              total: e.total,
            ),
          ),
        ),
        RowGroup(
          title: 'When you pay',
          children: [
            for (final i in installmentsFor(e,
                balance: e.total, registration: registration))
              ListRow(
                leading: ShareRing(i.share),
                title: i.name,
                subtitle: i.number == 3 && registration == 0
                    ? 'With the trimester fee'
                    : null,
                value: bdt(i.part),
              ),
          ],
        ),
      ],
    );
  }
}

class _CreditStepper extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;
  const _CreditStepper(this.value, {required this.onChanged});

  @override
  Widget build(BuildContext context) => ListRow(
        title: 'Credits next trimester',
        subtitle: 'The courses show here when pre-advising opens',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(AppIcons.remove, size: 18),
              tooltip: 'Fewer credits',
              onPressed: value > 1 ? () => onChanged(value - 1) : null,
            ),
            Text(credits(value),
                style: context.text.titleMedium
                    ?.copyWith(fontFeatures: tabularFigures)),
            IconButton(
              icon: const Icon(AppIcons.add, size: 18),
              tooltip: 'More credits',
              onPressed: value < 24 ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      );
}
