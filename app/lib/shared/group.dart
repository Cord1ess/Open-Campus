import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Corners of a cell in a connected group: wide on the outside of the group,
/// tight where cells meet.
BorderRadius groupCorners({
  int row = 0,
  int rows = 1,
  int col = 0,
  int cols = 1,
  double outer = Radii.lg,
  double inner = Radii.xs,
}) {
  final top = row == 0, bottom = row == rows - 1;
  final left = col == 0, right = col == cols - 1;
  Radius r(bool outside) => Radius.circular(outside ? outer : inner);
  return BorderRadius.only(
    topLeft: r(top && left),
    topRight: r(top && right),
    bottomLeft: r(bottom && left),
    bottomRight: r(bottom && right),
  );
}

/// Tells a [GroupItem] below it where in a vertical group it is.
class GroupSlot extends InheritedWidget {
  final int index;
  final int count;
  const GroupSlot(
      {super.key,
      required this.index,
      required this.count,
      required super.child});

  /// For the content of an item: what is in there is not in the group.
  const GroupSlot.outside({super.key, required super.child})
      : index = 0,
        count = 0;

  static GroupSlot? of(BuildContext context) {
    final slot = context.dependOnInheritedWidgetOfExactType<GroupSlot>();
    return slot == null || slot.count == 0 ? null : slot;
  }

  @override
  bool updateShouldNotify(GroupSlot old) =>
      old.index != index || old.count != count;
}

/// One piece of a connected group. Under the pointer or a finger, and while
/// selected, it rounds itself off and so stands out from its neighbours.
class GroupItem extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final Color? color;

  /// Null takes the corners from the [GroupSlot]; without a slot the item is
  /// part of a card already and draws no background.
  final BorderRadius? corners;
  const GroupItem({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.color,
    this.corners,
  });

  @override
  State<GroupItem> createState() => _GroupItemState();
}

class _GroupItemState extends State<GroupItem> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final slot = GroupSlot.of(context);
    final bare = widget.corners == null && slot == null;
    final rest = widget.corners ??
        (slot == null
            ? BorderRadius.circular(Radii.sm)
            : groupCorners(row: slot.index, rows: slot.count));
    final active =
        widget.selected || (widget.onTap != null && (_hover || _pressed));

    return TweenAnimationBuilder<BorderRadius?>(
      tween: BorderRadiusTween(
          end: active && !bare ? BorderRadius.circular(Radii.lg) : rest),
      duration: Motion.spatialFastTime,
      curve: Motion.spatialFast,
      builder: (context, corners, child) => Material(
        color: widget.selected
            ? scheme.secondaryContainer
            : bare
                ? Colors.transparent
                : widget.color ?? scheme.surface,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        animationDuration: Motion.effectsTime,
        child: child,
      ),
      child: widget.onTap == null
          ? GroupSlot.outside(child: widget.child)
          : InkWell(
              onTap: widget.onTap,
              onHover: (v) => setState(() => _hover = v),
              onHighlightChanged: (v) => setState(() => _pressed = v),
              child: GroupSlot.outside(child: widget.child),
            ),
    );
  }
}
