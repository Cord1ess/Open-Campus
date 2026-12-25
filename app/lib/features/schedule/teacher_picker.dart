import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../faculty/faculty_model.dart';
import '../faculty/teacher_list.dart';
import 'schedule_state.dart';

/// Chooses the teacher whose hours are on the calendar.
Future<void> pickTeacher(BuildContext context) =>
    showPane<void>(context, const _Picker());

class _Picker extends ConsumerStatefulWidget {
  const _Picker();

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  String _query = '';

  Widget _row(FacultyMember t, {String? role}) => ListRow(
        leading: TeacherTile(t.initials ?? t.name[0], size: 40),
        title: t.name,
        subtitle: role,
        subtitleLines: 2,
        chevron: false,
        onTap: () {
          ref.read(scheduleTeacherProvider.notifier).state =
              ScheduleTeacher.member(t);
          Navigator.of(context).pop();
        },
      );

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(ownTeachersProvider);
    return PaneLayout(
      title: 'Meet a teacher',
      header: TeacherSearch(onChanged: (q) => setState(() => _query = q)),
      action: 'Cancel',
      onAction: () => Navigator.of(context).pop(),
      body: ResourceView(
        provider: facultyProvider,
        showFreshness: false,
        errorTitle: 'Couldn’t load the teachers',
        builder: (faculty) => Stacked(
          children: [
            if (_query.isEmpty && own.isNotEmpty)
              RowGroup(
                title: 'Yours',
                children: [for (final t in own) _row(t.teacher, role: t.role)],
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_query.isEmpty && own.isNotEmpty)
                  const SectionHeading(title: 'Everyone'),
                TeacherList(faculty: faculty, query: _query, itemBuilder: _row),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
