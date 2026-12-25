import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'bill_model.dart';

/// Billed, paid and waived over every trimester. What was paid is hidden until
/// revealed.
class BillTotals extends StatelessWidget {
  final BillData bill;
  const BillTotals(this.bill, {super.key});

  @override
  Widget build(BuildContext context) {
    final waived = bill.waived == 0 ? null : bill.waived;
    return StatStrip(items: [
      StatBlock(
        label: 'Total billed',
        value: bdt(bill.totalBilled),
        numeric: bill.totalBilled,
        format: bdt,
        hue: Hue.peach,
      ),
      StatBlock(
        label: 'Total paid',
        value: bdt(bill.totalPaid),
        secretId: bill.totalPaid != null ? Secrets.totalPaid : null,
        hue: Hue.mint,
      ),
      StatBlock(
        label: 'Waived',
        value: bdt(waived),
        numeric: waived,
        format: bdt,
        hue: Hue.sky,
      ),
    ]);
  }
}
