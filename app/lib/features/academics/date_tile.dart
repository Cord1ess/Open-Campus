import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'calendar_model.dart';

extension CalendarEventTone on CalendarEventType {
  StatusTone get tone => switch (this) {
        CalendarEventType.exam => StatusTone.danger,
        CalendarEventType.payment => StatusTone.warning,
        CalendarEventType.holiday => StatusTone.success,
        CalendarEventType.registration => StatusTone.accent,
        CalendarEventType.classDay => StatusTone.info,
        CalendarEventType.other => StatusTone.neutral,
      };
}

/// An event's day over its month, in the colour of its kind.
class DateTile extends StatelessWidget {
  final CalendarEvent event;
  final bool muted;
  const DateTile(this.event, {super.key, this.muted = false});

  @override
  Widget build(BuildContext context) {
    final colors =
        context.palette.tone(muted ? StatusTone.neutral : event.type.tone);
    return Container(
      width: 44,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        color: colors.container,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${event.date.day}',
              style: context.text.titleMedium?.copyWith(
                  color: colors.onContainer,
                  height: 1.15,
                  fontFeatures: tabularFigures)),
          Text(monthShort(event.date),
              style: context.text.labelSmall
                  ?.copyWith(color: colors.onContainer, height: 1.1)),
        ],
      ),
    );
  }
}
