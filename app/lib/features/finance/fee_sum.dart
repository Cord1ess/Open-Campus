import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';

/// "3" or "1.5".
String credits(double c) => c.toStringAsFixed(c % 1 == 0 ? 0 : 1);

/// Amounts that add up to a [total], what is taken off in green.
class FeeSum extends StatelessWidget {
  final List<(String label, double amount)> rows;
  final String label;
  final double total;
  const FeeSum(
      {super.key,
      required this.rows,
      required this.label,
      required this.total});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, amount) in rows)
            KeyValueRow(
              label: label,
              value: '${amount < 0 ? '−' : ''}${bdt(amount.abs())}',
              valueColor: amount < 0
                  ? context.palette.tone(StatusTone.success).ink
                  : null,
            ),
          const Divider(height: Spacing.xl),
          KeyValueRow(label: label, value: bdt(total), emphasize: true),
        ],
      );
}
