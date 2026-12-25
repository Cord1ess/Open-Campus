import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'group.dart';

class SegmentOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final bool enabled;
  const SegmentOption(this.value, this.label, {this.icon, this.enabled = true});
}

/// Material 3 Expressive's connected button group: buttons a hair apart, of
/// which the selected one turns into a pill.
///
/// They share the width equally; with [expand] false each is as wide as its
/// label and the group scrolls, for a longer list of choices.
class SegmentedControl<T> extends StatelessWidget {
  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool expand;
  const SegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: groupGap),
          if (expand) Expanded(child: _segment(context, i)) else _segment(context, i),
        ],
      ],
    );
    if (!expand) {
      return SingleChildScrollView(
          scrollDirection: Axis.horizontal, primary: false, child: row);
    }
    // Full width on a phone, never a bar across a desktop window.
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: options.length * 180),
        child: row,
      ),
    );
  }

  Widget _segment(BuildContext context, int i) {
    final option = options[i];
    return _Segment(
      label: option.label,
      icon: option.icon,
      selected: option.value == value,
      enabled: option.enabled,
      corners: groupCorners(
          col: i, cols: options.length, outer: 20, inner: Radii.sm),
      onTap: () {
        if (option.value != value) onChanged(option.value);
      },
    );
  }
}

class _Segment extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final BorderRadius corners;
  final VoidCallback onTap;
  const _Segment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.corners,
    required this.onTap,
  });

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final corners = _pressed
        ? BorderRadius.circular(Radii.sm)
        : widget.selected
            ? BorderRadius.circular(20)
            : widget.corners;
    final ink = !widget.enabled
        ? scheme.onSurface.withValues(alpha: 0.38)
        : widget.selected
            ? scheme.onInverseSurface
            : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: widget.selected,
      inMutuallyExclusiveGroup: true,
      child: TweenAnimationBuilder<BorderRadius?>(
        tween: BorderRadiusTween(end: corners),
        duration: Motion.spatialFastTime,
        curve: Motion.spatialFast,
        builder: (context, corners, child) => Material(
          color: widget.selected
              ? scheme.inverseSurface
              : scheme.surfaceContainerHigh,
          borderRadius: corners,
          clipBehavior: Clip.antiAlias,
          animationDuration: Motion.effectsTime,
          child: child,
        ),
        child: InkWell(
          onTap: widget.enabled ? widget.onTap : null,
          onHighlightChanged: (v) => setState(() => _pressed = v),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 18, color: ink),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelLarge?.copyWith(color: ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
