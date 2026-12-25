import 'package:flutter/material.dart';

import '../../shared/widgets.dart';
import '../academics/marks_model.dart';

/// Weekly times as rows: the day, the time with any note, and the room.
class WeeklySlots extends StatelessWidget {
  final String title;
  final List<WeeklySlot> slots;
  const WeeklySlots({super.key, required this.title, required this.slots});

  @override
  Widget build(BuildContext context) => RowGroup(
        title: title,
        children: [
          for (final s in slots)
            ListRow(
              title: s.day,
              subtitle: [s.time, if (s.note != null) s.note!].join(' · '),
              subtitleLines: 3,
              value: s.room == null ? null : 'Room ${s.room}',
            ),
        ],
      );
}
