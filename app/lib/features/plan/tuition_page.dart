import 'package:flutter/material.dart';

import '../../core/domain/tuition.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'numeric_input.dart';

/// An estimate of what a trimester costs, from its credits and discounts. The
/// real bill is in Finance.
class TuitionPage extends StatefulWidget {
  const TuitionPage({super.key});

  @override
  State<TuitionPage> createState() => _TuitionPageState();
}

class _TuitionPageState extends State<TuitionPage> {
  final _new = TextEditingController();
  final _firstRetake = TextEditingController();
  final _laterRetake = TextEditingController();
  final _perCredit = TextEditingController(text: '6500');
  final _trimester = TextEditingController(text: '6500');
  double _waiver = 0;
  double _scholarship = 0;
  bool _late = false;
  bool _waiverFirst = false;

  @override
  void dispose() {
    for (final c in [
      _new,
      _firstRetake,
      _laterRetake,
      _perCredit,
      _trimester
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // Never negative, whatever was typed.
  static double _number(TextEditingController c) => clampNonNeg(c.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final input = TuitionInput(
      newCredits: _number(_new),
      retakeFirstCredits: _number(_firstRetake),
      retakeRegularCredits: _number(_laterRetake),
      perCreditFee: _number(_perCredit),
      trimesterFee: _number(_trimester),
      waiverPercent: _waiver,
      scholarshipPercent: _scholarship,
      lateRegistration: _late,
      waiverInFirstInstallment: _waiverFirst,
    );
    final credits = input.newCredits +
        input.retakeFirstCredits +
        input.retakeRegularCredits;

    return PageScaffold(
      title: 'Tuition estimate',
      body: TwoColumn(
        sideWidth: 400,
        side: Reveal(
          index: 1,
          child: _Estimate(credits > 0 ? calculateTuition(input) : null),
        ),
        main: Reveal(
          child: Stacked(
            children: [
              Section(
                title: 'Credits',
                child: Column(
                  children: [
                    _field(_new, 'New courses'),
                    const SizedBox(height: Spacing.md),
                    _field(_firstRetake, 'First retakes, at half price'),
                    const SizedBox(height: Spacing.md),
                    _field(_laterRetake, 'Later retakes'),
                  ],
                ),
              ),
              Section(
                title: 'Discounts',
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _percent('Waiver', _waiver,
                          (v) => setState(() => _waiver = v)),
                      _percent('Scholarship', _scholarship,
                          (v) => setState(() => _scholarship = v)),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        'A scholarship covers the first 13 credits; the waiver '
                        'applies to the rest.',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              Section(
                title: 'Fees',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _field(_perCredit, 'Per credit')),
                        const SizedBox(width: Spacing.md),
                        Expanded(child: _field(_trimester, 'Trimester fee')),
                      ],
                    ),
                    const SizedBox(height: Spacing.md),
                    RowGroup(
                      children: [
                        _switch(
                            'Late registration',
                            '${bdt(lateRegistrationFee)} extra',
                            _late,
                            (v) => setState(() => _late = v)),
                        _switch(
                            'Waiver counts from the 1st installment',
                            'It is then 40% of the fee after discounts',
                            _waiverFirst,
                            (v) => setState(() => _waiverFirst = v)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String label) => TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: decimalInput,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label),
      );

  Widget _percent(String label, double value, ValueChanged<double> onChanged) =>
      Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: context.text.titleSmall),
          ),
          Expanded(
            child: Slider(
              value: value,
              max: 100,
              divisions: 20,
              label: '${value.round()}%',
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 48,
            child: Text('${value.round()}%',
                textAlign: TextAlign.right,
                style: context.text.titleSmall
                    ?.copyWith(fontFeatures: tabularFigures)),
          ),
        ],
      );

  Widget _switch(String title, String subtitle, bool value,
          ValueChanged<bool> onChanged) =>
      MergeSemantics(
        child: ListRow(
          title: title,
          subtitle: subtitle,
          subtitleLines: 2,
          chevron: false,
          onTap: () => onChanged(!value),
          trailing: Switch(value: value, onChanged: onChanged),
        ),
      );
}

class _Estimate extends StatelessWidget {
  /// Null until there are credits to pay for.
  final TuitionResult? result;
  const _Estimate(this.result);

  @override
  Widget build(BuildContext context) {
    final r = result;
    final green = context.palette.tone(StatusTone.success).ink;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          colors: context.palette.tone(StatusTone.accent),
          padding: const EdgeInsets.all(Spacing.xl),
          child: StatBlock(
            label: 'You would pay',
            value: bdt(r?.netPayable),
            numeric: r?.netPayable,
            format: bdt,
            large: true,
            note: r == null ? 'Enter your credits' : null,
          ),
        ),
        AnimatedSize(
          duration: Motion.spatialFastTime,
          curve: Motion.settle,
          alignment: Alignment.topCenter,
          child: r == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: Spacing.xl),
                  child: Stacked(
                    children: [
                      Panel(
                        child: Column(
                          children: [
                            KeyValueRow(
                                label: 'New courses', value: bdt(r.newTuition)),
                            if (r.retakeFirstTuition > 0)
                              KeyValueRow(
                                  label: 'First retakes',
                                  value: bdt(r.retakeFirstTuition)),
                            if (r.retakeRegularTuition > 0)
                              KeyValueRow(
                                  label: 'Later retakes',
                                  value: bdt(r.retakeRegularTuition)),
                            KeyValueRow(
                                label: 'Trimester fees',
                                value: bdt(r.adminFees)),
                            for (final d in r.discounts)
                              KeyValueRow(
                                  label: d.label,
                                  value: '−${bdt(d.amount)}',
                                  valueColor: green),
                          ],
                        ),
                      ),
                      Section(
                        title: 'Installments',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            StatStrip(items: [
                              for (final (i, amount) in [
                                r.firstInstallment,
                                r.secondInstallment,
                                r.thirdInstallment,
                              ].indexed)
                                StatBlock(
                                    label: const ['1st', '2nd', '3rd'][i],
                                    value: bdt(amount)),
                            ]),
                            const SizedBox(height: Spacing.sm),
                            Text(r.installmentMethod,
                                style: context.text.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
