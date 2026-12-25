import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/motion.dart';
import 'app_icons.dart';

class ChoiceOption<T> {
  final T value;
  final String label;

  /// Something small behind the label, such as the points of a grade.
  final String? note;
  const ChoiceOption(this.value, this.label, {this.note});
}

/// One choice out of a longer list: a pill with what is chosen, which opens a
/// menu below itself.
class ChoiceMenu<T> extends StatefulWidget {
  final List<ChoiceOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// What is being chosen, for screen readers.
  final String label;

  /// Null takes the width there is.
  final double? width;

  /// How wide the menu is at least.
  final double menuWidth;
  const ChoiceMenu({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.label,
    this.width,
    this.menuWidth = 176,
  });

  @override
  State<ChoiceMenu<T>> createState() => _ChoiceMenuState<T>();
}

class _ChoiceMenuState<T> extends State<ChoiceMenu<T>> {
  final _menu = MenuController();
  bool _open = false;

  @override
  Widget build(BuildContext context) => widget.width == null
      ? LayoutBuilder(builder: (context, c) => _anchor(context, c.maxWidth))
      : SizedBox(width: widget.width, child: _anchor(context, widget.width!));

  Widget _anchor(BuildContext context, double width) {
    final scheme = context.scheme;
    final chosen =
        widget.options.where((o) => o.value == widget.value).firstOrNull;
    final menuWidth = width > widget.menuWidth ? width : widget.menuWidth;
    return MenuAnchor(
      controller: _menu,
      onOpen: () => setState(() => _open = true),
      onClose: () {
        if (mounted) setState(() => _open = false);
      },
      // Ends where the button does.
      alignmentOffset: Offset(-menuWidth, Spacing.xs),
      style: MenuStyle(
        alignment: Alignment.bottomRight,
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainer),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(Spacing.xs)),
        minimumSize: WidgetStatePropertyAll(Size(menuWidth, 0)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: scheme.outlineVariant),
        )),
      ),
      menuChildren: [
        for (final o in widget.options)
          _item(context, o, menuWidth - 2 * Spacing.xs),
      ],
      child: Semantics(
        button: true,
        expanded: _open,
        label: widget.label,
        child: TweenAnimationBuilder<BorderRadius?>(
          tween: BorderRadiusTween(
              end: BorderRadius.circular(_open ? Radii.md : Radii.lg)),
          duration: Motion.spatialFastTime,
          curve: Motion.spatialFast,
          builder: (context, corners, child) => Material(
            color:
                _open ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
            borderRadius: corners,
            clipBehavior: Clip.antiAlias,
            animationDuration: Motion.effectsTime,
            child: child,
          ),
          child: InkWell(
            onTap: () => _open ? _menu.close() : _menu.open(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    Spacing.lg, Spacing.sm, Spacing.sm, Spacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(chosen?.label ?? '—',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall),
                    ),
                    if (chosen?.note case final note?)
                      Padding(
                        padding: const EdgeInsets.only(left: Spacing.xs),
                        child: Text(note,
                            style: context.text.bodySmall
                                ?.copyWith(fontFeatures: tabularFigures)),
                      ),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: reduceMotion(context)
                          ? Duration.zero
                          : Motion.spatialFastTime,
                      curve: Motion.spatialFast,
                      child: Icon(AppIcons.expand,
                          size: 20, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, ChoiceOption<T> option, double width) {
    final scheme = context.scheme;
    final selected = option.value == widget.value;
    return Semantics(
      selected: selected,
      child: MenuItemButton(
        autofocus: selected,
        onPressed: () {
          if (!selected) widget.onChanged(option.value);
        },
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(width, 44)),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: Spacing.md)),
          backgroundColor: WidgetStatePropertyAll(
              selected ? scheme.secondaryContainer : Colors.transparent),
          foregroundColor: WidgetStatePropertyAll(
              selected ? scheme.onSecondaryContainer : scheme.onSurface),
          textStyle: WidgetStatePropertyAll(
              selected ? context.text.titleSmall : context.text.bodyMedium),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.md))),
        ),
        trailingIcon: option.note == null
            ? null
            : Text(option.note!,
                style: context.text.bodySmall
                    ?.copyWith(fontFeatures: tabularFigures)),
        child: Text(option.label, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
