import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../status_badge.dart';

/// Small pill toggle used in chart control rows.
class ChartChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;
  const ChartChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = context.scheme;
    final fg = selected ? p.onInk : scheme.onSurfaceVariant;
    final chip = Semantics(
      button: true,
      selected: selected,
      label: tooltip ?? label,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: AnimatedContainer(
          duration: Motion.fast,
          height: 32,
          padding: EdgeInsets.symmetric(
              horizontal: label.isEmpty ? Spacing.sm : Spacing.md),
          decoration: BoxDecoration(
            color: selected ? p.ink : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(Radii.full),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) Icon(icon, size: 16, color: fg),
              if (icon != null && label.isNotEmpty) const SizedBox(width: 4),
              if (label.isNotEmpty)
                Text(label,
                    style: context.text.labelMedium?.copyWith(
                        color: fg,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip!, child: chip);
  }
}

/// Names a series and switches it on or off.
class LegendChip extends StatelessWidget {
  final String name;
  final Color color;
  final bool on;
  final VoidCallback onTap;
  const LegendChip({
    super.key,
    required this.name,
    required this.color,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Semantics(
      button: true,
      toggled: on,
      label: '$name series',
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.full),
            border: Border.all(
                color: on ? Colors.transparent : scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusDot(on ? color : scheme.outline, size: 9),
              const SizedBox(width: 6),
              Text(name,
                  style: context.text.labelMedium?.copyWith(
                      color: on ? scheme.onSurface : scheme.onSurfaceVariant,
                      decoration: on ? null : TextDecoration.lineThrough)),
            ],
          ),
        ),
      ),
    );
  }
}
