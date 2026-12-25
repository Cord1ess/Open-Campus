import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Material's window-size classes. Beside the navigation rail the shell reports
/// the width that is left, so these always describe the room a page really has.
class Breakpoints {
  static const medium = 600.0;
  static const expanded = 840.0;
  static const large = 1200.0;

  /// Beyond this a page stops growing and its gutters do.
  static const contentMaxWidth = 1360.0;

  /// For pages that are read or filled in rather than scanned.
  static const readingMaxWidth = 720.0;

  static double width(BuildContext c) => MediaQuery.sizeOf(c).width;
  static bool isCompact(BuildContext c) => width(c) < medium;

  /// Room for two panes side by side.
  static bool isExpanded(BuildContext c) => width(c) >= expanded;

  /// Space at the sides of a page.
  static double gutter(BuildContext c) =>
      isCompact(c) ? Spacing.lg : Spacing.xl;
}

/// Equal columns, as many as fit at [minWidth] each, up to [maxColumns].
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth;
  final int maxColumns;
  final double spacing;

  /// Makes the cells of a row equally tall.
  final bool stretch;
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minWidth = 300,
    this.maxColumns = 3,
    this.spacing = Spacing.lg,
    this.stretch = false,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final fit = (c.maxWidth + spacing) ~/ (minWidth + spacing);
        final cols = fit.clamp(1, maxColumns);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i += cols) ...[
              if (i > 0) SizedBox(height: spacing),
              _row(i, cols),
            ],
          ],
        );
      });

  Widget _row(int start, int cols) {
    if (cols == 1) return children[start];
    final row = Row(
      crossAxisAlignment:
          stretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      children: [
        for (var j = start; j < start + cols; j++) ...[
          if (j > start) SizedBox(width: spacing),
          Expanded(
              child: j < children.length ? children[j] : const SizedBox()),
        ],
      ],
    );
    return stretch ? IntrinsicHeight(child: row) : row;
  }
}

/// A main column with a narrower one beside it, stacked when there is no room.
class TwoColumn extends StatelessWidget {
  final Widget main;
  final Widget side;
  final double sideWidth;
  final double gap;

  /// Puts [side] on top when they are stacked.
  final bool sideOnTop;
  const TwoColumn({
    super.key,
    required this.main,
    required this.side,
    this.sideWidth = 360,
    this.gap = Spacing.xl,
    this.sideOnTop = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!Breakpoints.isExpanded(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: sideOnTop
            ? [side, SizedBox(height: gap), main]
            : [main, SizedBox(height: gap), side],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: main),
        SizedBox(width: gap),
        SizedBox(width: sideWidth, child: side),
      ],
    );
  }
}

/// Children one below another, [gap] apart.
class Stacked extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const Stacked({super.key, required this.children, this.gap = Spacing.xl});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      );
}
