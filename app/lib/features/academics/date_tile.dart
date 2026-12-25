import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'calendar_model.dart';

/// Pastel tile with an event's day over its month, coloured by the event type.
class DateTile extends StatelessWidget {
  final CalendarEvent event;
  final bool muted;
  const DateTile(this.event, {super.key, this.muted = false});

  static Hue _hue(CalendarEventType t) => switch (t) {
        CalendarEventType.exam => Hue.rose,
        CalendarEventType.payment => Hue.lemon,
        CalendarEventType.holiday => Hue.mint,
        CalendarEventType.registration => Hue.peach,
        CalendarEventType.classDay => Hue.sky,
        CalendarEventType.other => Hue.lavender,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = context.scheme;
    final fg = muted ? scheme.onSurfaceVariant : p.onContainer;
    return Container(
      width: 48,
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      decoration: BoxDecoration(
        color:
            muted ? scheme.surfaceContainerHigh : p.container(_hue(event.type)),
        borderRadius: BorderRadius.circular(Radii.sm + 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${event.date.day}',
              style: context.text.titleMedium?.copyWith(
                  color: fg, height: 1.05, fontFeatures: tabularFigures)),
          Text(monthShort(event.date),
              style: context.text.labelSmall?.copyWith(color: fg)),
        ],
      ),
    );
  }
}
