import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme/app_theme.dart';
import 'responsive.dart';

/// A long column that builds its first [chunk] children and adds more as the
/// reader gets near the end. Unlike a sliver it can sit inside cards, grids and
/// expanding rows.
class LazyColumn extends StatefulWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;
  final int chunk;

  /// What the list shows, e.g. the search query: when it changes, the list starts
  /// small again. A mere change of [itemCount] keeps the reader's place.
  final Object? contents;
  const LazyColumn({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 0,
    this.chunk = 8,
    this.contents,
  });

  @override
  State<LazyColumn> createState() => _LazyColumnState();
}

class _LazyColumnState extends State<LazyColumn> {
  late int _shown = widget.chunk;
  ScrollPosition? _scroll;
  bool _checkQueued = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.maybeSizeOf(context); // check again when the window is resized
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_queueCheck);
      _scroll = scroll?..addListener(_queueCheck);
    }
    _queueCheck();
  }

  @override
  void didUpdateWidget(LazyColumn old) {
    super.didUpdateWidget(old);
    if (old.contents != widget.contents) _shown = widget.chunk;
    _queueCheck();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_queueCheck);
    super.dispose();
  }

  void _queueCheck() {
    if (_checkQueued || _shown >= widget.itemCount) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (!mounted || _shown >= widget.itemCount || !_endIsNear()) return;
      setState(() => _shown += widget.chunk);
      _queueCheck();
    });
  }

  /// Whether the last built child is within a screen below the visible part.
  bool _endIsNear() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return true;
    final end = MatrixUtils.transformPoint(
        box.getTransformTo(viewport), Offset(0, box.size.height));
    return end.dy < viewport.paintBounds.height * 2;
  }

  @override
  Widget build(BuildContext context) {
    final count = math.min(_shown, widget.itemCount);
    // Collapsing items can leave the page too short to scroll, so a change of
    // height has to be noticed as well.
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _queueCheck();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0 && widget.gap > 0) SizedBox(height: widget.gap),
              widget.itemBuilder(context, i),
            ],
          ],
        ),
      ),
    );
  }
}

/// A [LazyColumn] of rows with as many equal columns as fit, up to
/// [maxColumns]. Cells keep their natural height, aligned at the top.
class LazyGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final int maxColumns;
  final double spacing;
  final double runSpacing;

  /// Rows added at a time.
  final int chunk;

  /// See [LazyColumn.contents].
  final Object? contents;
  const LazyGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.maxColumns = 2,
    this.spacing = Spacing.lg,
    this.runSpacing = Spacing.lg,
    this.chunk = 4,
    this.contents,
  });

  @override
  Widget build(BuildContext context) {
    final cols = Breakpoints.columns(context, max: maxColumns);
    if (cols <= 1) {
      return LazyColumn(
        itemCount: itemCount,
        itemBuilder: itemBuilder,
        gap: runSpacing,
        chunk: chunk,
        contents: contents,
      );
    }
    return LazyColumn(
      itemCount: (itemCount / cols).ceil(),
      gap: runSpacing,
      chunk: chunk,
      contents: contents,
      itemBuilder: (context, row) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < cols; c++) ...[
            if (c > 0) SizedBox(width: spacing),
            Expanded(
              child: row * cols + c < itemCount
                  ? itemBuilder(context, row * cols + c)
                  : const SizedBox(),
            ),
          ],
        ],
      ),
    );
  }
}
