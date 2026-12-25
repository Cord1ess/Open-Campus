import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';
import 'app_icons.dart';
import 'group.dart';
import 'responsive.dart';

/// The title of a group of content, with something small at its right.
class SectionHeading extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHeading({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium),
    );
    final small = trailing == null
        ? null
        : DefaultTextStyle.merge(
            style: context.text.labelMedium
                ?.copyWith(color: context.scheme.onSurfaceVariant),
            child: trailing!,
          );
    // Large text leaves no room for both on one line.
    final stacked = small != null &&
        MediaQuery.textScalerOf(context).scale(10) > 15 &&
        Breakpoints.isCompact(context);
    return Padding(
      padding: const EdgeInsets.only(left: Spacing.xs, bottom: Spacing.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, small],
              )
            : Row(
                children: [
                  Expanded(child: heading),
                  if (small != null) ...[
                    const SizedBox(width: Spacing.md),
                    small,
                  ],
                ],
              ),
      ),
    );
  }
}

/// A heading and its content.
class Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;
  const Section(
      {super.key, required this.title, this.trailing, required this.child});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SectionHeading(title: title, trailing: trailing),
          child,
        ],
      );
}

/// A card. In a [color] of its own it is the focal block of its screen, with
/// wider corners; [onColor] is then the colour of what is on it.
class Panel extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  /// Makes it the main card of the page.
  final ToneColors? colors;
  final EdgeInsetsGeometry padding;
  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.colors,
    this.padding = const EdgeInsets.all(Spacing.xl - 4),
  });

  @override
  Widget build(BuildContext context) {
    Widget content = Padding(padding: padding, child: child);
    if (colors?.onCard case final on?) {
      content = DefaultTextStyle.merge(
        style: TextStyle(color: on),
        child: IconTheme.merge(data: IconThemeData(color: on), child: content),
      );
    }
    final card = Material(
      color: colors?.card ?? context.scheme.surface,
      borderRadius: BorderRadius.circular(colors == null ? Radii.lg : Radii.xl),
      clipBehavior: Clip.antiAlias,
      animationDuration: Motion.effectsTime,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
    return onTap == null ? card : PressScale(child: card);
  }
}

/// Material 3 Expressive's segmented list: each row in a container of its own,
/// a hair apart, with the group's corners on the outside. The rows are
/// [ListRow]s, [RowFrame]s or [GroupItem]s.
class RowGroup extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  const RowGroup(
      {super.key, this.title, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) SectionHeading(title: title!, trailing: trailing),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: groupGap),
            GroupSlot(index: i, count: children.length, child: children[i]),
          ],
        ],
      );
}

/// A row of its own making in a [RowGroup]: standard insets around [child],
/// with [leading] and [trailing] at either side.
class RowFrame extends StatelessWidget {
  final Widget? leading;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  const RowFrame({
    super.key,
    this.leading,
    required this.child,
    this.trailing,
    this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) => GroupItem(
        onTap: onTap,
        selected: selected,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Spacing.lg, vertical: 10),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: Spacing.lg),
                ],
                Expanded(child: child),
                if (trailing != null) ...[
                  const SizedBox(width: Spacing.md),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      );
}

/// The usual row: icon, title, subtitle, and a value, a widget or an arrow.
class ListRow extends StatelessWidget {
  final IconData? icon;

  /// Instead of [icon].
  final Widget? leading;
  final String title;
  final String? subtitle;
  final int subtitleLines;
  final String? value;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Opens outside the app.
  final bool external;
  final bool chevron;
  final bool selected;
  final Color? titleColor;

  const ListRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleLines = 3,
    this.value,
    this.valueColor,
    this.trailing,
    this.onTap,
    this.external = false,
    this.chevron = true,
    this.selected = false,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return GroupItem(
      onTap: onTap,
      selected: selected,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: Spacing.lg, vertical: 10),
          child: LayoutBuilder(builder: (context, c) {
            // Leaves the title half of the row, however long the value.
            final end = BoxConstraints(maxWidth: c.maxWidth * 0.5);
            return Row(
              children: [
                if (leading != null || icon != null) ...[
                  leading ??
                      Icon(icon,
                          size: 22,
                          color: titleColor ?? scheme.onSurfaceVariant),
                  const SizedBox(width: Spacing.lg),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall
                              ?.copyWith(color: titleColor)),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(subtitle!,
                            maxLines: subtitleLines,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall),
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: Spacing.md),
                  ConstrainedBox(
                    constraints: end,
                    child: Text(value!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: context.text.titleSmall?.copyWith(
                            color: valueColor, fontFeatures: tabularFigures)),
                  ),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: Spacing.md),
                  ConstrainedBox(constraints: end, child: trailing!),
                ],
                if (onTap != null && (chevron || external)) ...[
                  const SizedBox(width: Spacing.sm),
                  Icon(external ? AppIcons.external : AppIcons.chevron,
                      size: external ? 18 : 20, color: scheme.onSurfaceVariant),
                ],
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// A row that opens to show more below itself.
class ExpandRow extends StatefulWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final bool initiallyOpen;
  const ExpandRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.initiallyOpen = false,
  });

  @override
  State<ExpandRow> createState() => _ExpandRowState();
}

class _ExpandRowState extends State<ExpandRow> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) => GroupItem(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            MergeSemantics(
              child: Semantics(
                expanded: _open,
                child: InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 60),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.lg, vertical: 10),
                      child: Row(
                        children: [
                          if (widget.leading != null) ...[
                            widget.leading!,
                            const SizedBox(width: Spacing.lg),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(widget.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall),
                                if (widget.subtitle != null)
                                  Text(widget.subtitle!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          if (widget.trailing != null) ...[
                            const SizedBox(width: Spacing.md),
                            Flexible(flex: 0, child: widget.trailing!),
                          ],
                          const SizedBox(width: Spacing.sm),
                          AnimatedRotation(
                            turns: _open ? 0.5 : 0,
                            duration: Motion.spatialFastTime,
                            curve: Motion.spatialFast,
                            child: Icon(AppIcons.expand,
                                size: 22,
                                color: context.scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: Motion.spatialFastTime,
              curve: Motion.settle,
              alignment: Alignment.topCenter,
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                          Spacing.lg, 0, Spacing.lg, Spacing.lg),
                      child: widget.child,
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      );
}

/// A label and its value on one line of a card.
class KeyValueRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasize;
  final Color? valueColor;
  const KeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasize = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: LayoutBuilder(
        builder: (context, c) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(label,
                  style: emphasize
                      ? text.titleSmall
                      : text.bodyMedium
                          ?.copyWith(color: context.scheme.onSurfaceVariant)),
            ),
            const SizedBox(width: Spacing.lg),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.62),
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: (emphasize ? text.titleMedium : text.titleSmall)
                      ?.copyWith(
                          color: valueColor, fontFeatures: tabularFigures)),
            ),
          ],
        ),
      ),
    );
  }
}
