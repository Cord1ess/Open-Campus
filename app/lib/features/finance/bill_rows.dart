import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import 'bill_model.dart';

/// One line of a bill: a charge, a payment or a waiver, with which way the
/// money goes in its sign.
class BillRow extends StatelessWidget {
  final BillItem item;

  /// Says when it was billed or paid.
  final bool dated;
  const BillRow(this.item, {super.key, this.dated = false});

  @override
  Widget build(BuildContext context) {
    final green = context.palette.tone(StatusTone.success).ink;
    final kind = item.kind;
    final code = item.courseCode;
    final course = kind == BillKind.charge && code != null;
    final (amount, color) = switch (kind) {
      BillKind.payment => ('+${bdt((item.payment ?? 0).abs())}', green),
      BillKind.adjustment when item.waiver < 0 => (bdt(-item.waiver), null),
      BillKind.adjustment => ('−${bdt(item.waiver)}', green),
      BillKind.charge => (bdt(item.netCharge), null),
    };
    final details = [
      if (course && item.feeType != null && item.feeType != code) item.feeType!,
      if (course && item.credit != null)
        '${item.credit!.toStringAsFixed(item.credit! % 1 == 0 ? 0 : 1)} cr',
      if (dated) ...[item.date?.trim() ?? '', item.remark?.trim() ?? ''],
    ].where((s) => s.isNotEmpty).join(' · ');

    final trailing = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(amount,
            style: context.text.titleSmall
                ?.copyWith(color: color, fontFeatures: tabularFigures)),
        if (kind == BillKind.charge && item.waiver > 0)
          Text('−${bdt(item.waiver)} waived',
              style: context.text.bodySmall?.copyWith(color: green)),
      ],
    );
    if (!course) {
      return ListRow(
        title: item.feeType ??
            code ??
            switch (kind) {
              BillKind.payment => 'Payment',
              BillKind.adjustment => 'Waiver',
              BillKind.charge => 'Fee',
            },
        subtitle: details,
        subtitleLines: 2,
        trailing: trailing,
      );
    }
    return RowFrame(
      trailing: trailing,
      child: CourseName(code: code, extra: details),
    );
  }
}
