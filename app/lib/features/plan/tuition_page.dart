import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/course_code.dart';
import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/advising_model.dart';
import '../common/course_colors.dart';
import '../common/course_names.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/bill_model.dart';
import '../finance/fee_sum.dart';
import '../finance/finance_page.dart';
import '../finance/payment_plan.dart';
import 'transcript.dart';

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
  /// By normalized code. Null until the student changes what they chose in
  /// pre-advising.
  Set<String>? _picked;

  /// Used while UCAM has no courses to choose from.
  double? _credits;
  double? _waiver;

  static String _key(OfferedCourse c) => normalizeCourseCode(c.code ?? '');

  /// The share of the tuition waived this trimester, or in the one before: UIU
  /// enters waivers weeks after the fees.
  double _usualWaiver(Transcript? transcript) {
    for (final f in widget.bill.fees.take(2)) {
      if (f.waived <= 0) continue;
      final titles = ref.read(courseTitlesProvider);
      // First retakes are known by their discount.
      bool uncovered(String key) =>
          isProjectCourse(titles[key]) ||
          (transcript?.attempts(key, before: termCode(f.term)) ?? 0) > 1;
      final rest = [
        for (final MapEntry(key: code, value: c) in f.courses.entries)
          if (uncovered(normalizeCourseCode(code))) c
      ].fold(0.0, (sum, c) => sum + c);
      final covered =
          f.tuition - 2 * f.retakeDiscount - rest * (f.perCredit ?? 0);
      if (covered <= 0) continue;
      final share = f.waived / covered;
      return waiverShares
          .reduce((a, b) => (share - b).abs() < (share - a).abs() ? b : a);
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final fees = widget.bill.pricedFees;
    final perCredit = fees?.perCredit ?? usualPerCredit;
    final trimesterFee =
        (fees?.trimesterFee ?? 0) > 0 ? fees!.trimesterFee : usualTrimesterFee;
    final advising = ref.watch(advisingProvider);
    final offer = advising.dataOrNull ?? const AdvisingData();
    final transcript = switch (ref.watch(courseHistoryProvider).dataOrNull) {
      final history? => Transcript(history),
      null => null,
    };

    // Until pre-advising opens, UCAM lists this trimester's courses as taken.
    final mine = {
      for (final c in offer.taken)
        if (_key(c).isNotEmpty && !(transcript?.isOfNow(_key(c)) ?? false))
          _key(c)
    };
    final courses = {
      for (final c in offer.taken)
        if (mine.contains(_key(c))) _key(c): c,
      for (final c in offer.offered)
        if (_key(c).isNotEmpty && !(transcript?.isRunning(_key(c)) ?? false))
          _key(c): c,
    };
    final picked = _picked ?? mine;
    final waiver = _waiver ?? _usualWaiver(transcript);
    final credits =
        _credits ?? ((fees?.credits ?? 0) > 0 ? fees!.credits : 12.0);

    int attempts(String key) => transcript?.attempts(key) ?? 0;
    final estimate = FeeEstimate.of(
      [
        if (courses.isEmpty)
          FeeCourse(credits)
        else
          for (final key in picked)
            if (courses[key] case final c?)
              FeeCourse(
                c.credit ?? 0,
                firstRetake: attempts(key) == 1,
                waivable: attempts(key) == 0 && !isProjectCourse(c.title),
              ),
      ],
      perCredit: perCredit,
      trimesterFee: trimesterFee,
      waiver: waiver,
    );
    final chosen = courses.isNotEmpty && picked.isEmpty ? null : estimate;

    void toggle(String key) => setState(() => _picked =
        picked.contains(key) ? ({...picked}..remove(key)) : {...picked, key});

    Widget row(String key) {
      final c = courses[key]!;
      final before = attempts(key);
      final cost = perCredit * (c.credit ?? 0) * (before == 1 ? 0.5 : 1);
      return MergeSemantics(
        child: Semantics(
          checked: picked.contains(key),
          child: RowFrame(
            onTap: () => toggle(key),
            trailing: CheckMark(
                on: picked.contains(key),
                colors: ref.courseColors(context, c.code!)),
            child: CourseName(
              code: c.code!,
              title: c.title,
              extra: [
                bdt(cost),
                if (before == 1) 'second time, half price',
                if (before > 1) 'taken $before times, full price',
              ].join(' · '),
            ),
          ),
        ),
      );
    }

    final others = [
      for (final key in courses.keys)
        if (!mine.contains(key)) key
    ];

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
          else if (courses.isEmpty)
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
                  children: [for (final key in mine) row(key)],
                ),
              ),
            if (others.isNotEmpty)
              Reveal(
                index: 2,
                child: RowGroup(
                  title: mine.isEmpty ? 'Tap what you’ll take' : 'Add a course',
                  children: [for (final key in others) row(key)],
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
                    onChanged: (v) => setState(() => _waiver = v),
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

/// The tuition waivers UIU gives.
const waiverShares = [0.0, 0.2, 0.25, 0.5, 1.0];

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
