import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';
import 'group.dart';
import 'secret_value.dart';

/// A figure with its label.
///
/// [secretId] hides it behind an eye (see [SecretText]); [numeric] with
/// [format] counts up to it.
class StatBlock extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final Color? valueColor;
  final bool large;
  final VoidCallback? onTap;
  final String? secretId;
  final double? numeric;
  final String Function(double v)? format;

  const StatBlock({
    super.key,
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
    this.large = false,
    this.onTap,
    this.secretId,
    this.numeric,
    this.format,
  });

  @override
  Widget build(BuildContext context) {
    // Inherits the colour of a coloured card.
    final ink = DefaultTextStyle.of(context).style.color;
    final soft = ink?.withValues(alpha: 0.78);
    final style =
        (large ? context.text.displaySmall : context.text.headlineSmall)
            ?.copyWith(color: valueColor ?? ink, fontFeatures: tabularFigures);

    final Widget figure;
    if (secretId != null) {
      figure = SecretText(
          id: secretId!, value: value, style: style, iconSize: large ? 22 : 18);
    } else if (numeric != null && format != null) {
      figure = CountUp(value: numeric!, format: format!, style: style);
    } else {
      figure = Text(value, maxLines: 1, style: style);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelMedium?.copyWith(color: soft)),
        const SizedBox(height: Spacing.xxs),
        // FittedBox reports the unscaled height of its child to a parent that
        // asks for intrinsic sizes, so the line height is pinned.
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(style!.fontSize!) *
                  style.height! +
              2,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: figure,
          ),
        ),
        if (note != null)
          Text(note!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(color: soft)),
      ],
    );
  }
}

/// Figures side by side as one connected group; four become two by two where
/// it is narrow.
class StatStrip extends StatelessWidget {
  final List<StatBlock> items;
  const StatStrip({super.key, required this.items});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = items.length;
        final cols = n > 3 && c.maxWidth < 520 ? 2 : n;
        final rows = (n / cols).ceil();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows; r++) ...[
              if (r > 0) const SizedBox(height: groupGap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = r * cols;
                        i < n && i < (r + 1) * cols;
                        i++) ...[
                      if (i > r * cols) const SizedBox(width: groupGap),
                      Expanded(
                        child: GroupItem(
                          onTap: items[i].onTap,
                          corners: groupCorners(
                            row: r,
                            rows: rows,
                            col: i - r * cols,
                            cols: r == rows - 1 ? n - r * cols : cols,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: Spacing.lg, vertical: 14),
                            child: items[i],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      });
}
