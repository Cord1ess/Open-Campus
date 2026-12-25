import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../faculty/teacher_list.dart';
import 'schedule_state.dart';

/// Puts teachers on the calendar or takes them off.
Future<void> pickTeachers(BuildContext context) =>
    showPane<void>(context, const _Picker());

class _Picker extends ConsumerStatefulWidget {
  const _Picker();

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final picked = ref.watch(scheduleTeachersProvider);
    return PaneLayout(
      title: 'Whose hours do you need?',
      header: TeacherSearch(
          autofocus: true, onChanged: (q) => setState(() => _query = q)),
      action: 'Done',
      onAction: () => Navigator.of(context).pop(),
      body: ResourceView(
        provider: facultyProvider,
        showFreshness: false,
        errorTitle: 'Couldn’t load the teachers',
        builder: (faculty) => TeacherList(
          faculty: faculty,
          query: _query,
          itemBuilder: (t) {
            final entry = ScheduleTeacher.member(t);
            final on = picked.any((p) => p.id == entry.id);
            return ListRow(
              title: t.name,
              subtitle: t.initials,
              trailing: Icon(on ? AppIcons.added : AppIcons.addTo,
                  color: on
                      ? context.palette.tone(StatusTone.info).ink
                      : context.scheme.onSurfaceVariant),
              chevron: false,
              onTap: () =>
                  ref.read(scheduleTeachersProvider.notifier).toggle(entry),
            );
          },
        ),
      ),
    );
  }
}
