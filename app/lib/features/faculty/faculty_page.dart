import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'faculty_model.dart';
import 'teacher_list.dart';
import 'teacher_page.dart';

/// Every teacher of the current trimester. One opens their week: beside the list
/// where there is room, else on a page of its own.
class FacultyPage extends ConsumerStatefulWidget {
  const FacultyPage({super.key});

  @override
  ConsumerState<FacultyPage> createState() => _FacultyPageState();
}

class _FacultyPageState extends ConsumerState<FacultyPage> {
  String _query = '';
  FacultyMember? _open;

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isExpanded(context);
    final open = _open;
    final list = ResourceView(
      provider: facultyProvider,
      loadingLabel: 'Loading teachers…',
      errorTitle: 'Couldn’t load the teachers',
      builder: (faculty) => Stacked(
        gap: Spacing.md,
        children: [
          TeacherSearch(onChanged: (q) => setState(() => _query = q)),
          TeacherList(
            faculty: faculty,
            query: _query,
            itemBuilder: (t) => ListRow(
              leading: TeacherTile(t.initials ?? t.name[0], size: 40),
              title: t.name,
              selected: wide && t.id == open?.id,
              chevron: !wide,
              onTap: () => wide
                  ? setState(() => _open = t)
                  : context.push(TeacherPage(t)),
            ),
          ),
        ],
      ),
    );

    final trimester = ref.watch(facultyProvider).dataOrNull?.trimester;
    return PageScaffold(
      title: trimester == null ? 'Faculty' : 'Faculty · $trimester',
      onRefresh: () => ref.refreshAll([facultyProvider]),
      side: wide ? list : null,
      sideFirst: true,
      body: !wide
          ? list
          : open == null
              ? const EmptyState(
                  icon: AppIcons.faculty,
                  tone: StatusTone.info,
                  title: 'Pick a teacher',
                  message: 'You’ll see their classes and counselling hours, '
                      'and which of them fit your own week.',
                )
              : TeacherWeek(open, key: ValueKey(open.id)),
    );
  }
}
