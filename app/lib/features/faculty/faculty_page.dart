import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/weekly_slots.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'faculty_model.dart';

/// Every teacher of the current trimester; one opens their week.
class FacultyPage extends ConsumerStatefulWidget {
  const FacultyPage({super.key});

  @override
  ConsumerState<FacultyPage> createState() => _FacultyPageState();
}

class _FacultyPageState extends ConsumerState<FacultyPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Faculty Schedules',
        onRefresh: () => ref.refreshAll([facultyProvider]),
        body: ResourceView(
          provider: facultyProvider,
          loadingLabel: 'Loading teachers…',
          errorTitle: 'Couldn’t load the teachers',
          builder: _content,
        ),
      );

  Widget _content(FacultyData faculty) {
    if (faculty.teachers.isEmpty) {
      return const EmptyState(
        icon: AppIcons.faculty,
        title: 'No schedules yet',
        message: 'UIU hasn’t published this trimester’s faculty schedules.',
      );
    }
    final query = _search.text.trim();
    final shown = query.isEmpty
        ? faculty.teachers
        : faculty.teachers.where((t) => t.matches(query)).toList();
    return Stacked(
      gap: Spacing.lg,
      children: [
        FormWidth(
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search name or initials',
              prefixIcon: const Icon(AppIcons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(AppIcons.clear),
                      tooltip: 'Clear',
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        if (shown.isEmpty)
          EmptyState(
            icon: AppIcons.search,
            title: 'No matches',
            message: 'No teacher matches “$query”.',
            compact: true,
          )
        else
          Section(
            title: faculty.trimester ?? 'This trimester',
            trailing: Text(
                shown.length == 1 ? '1 teacher' : '${shown.length} teachers'),
            child: Material(
              color: context.scheme.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.lg)),
              clipBehavior: Clip.antiAlias,
              child: LazyColumn(
                contents: query,
                chunk: 20,
                itemCount: shown.length,
                itemBuilder: (context, i) => ListRow(
                  title: shown[i].name,
                  value: shown[i].initials,
                  onTap: () => context.push(TeacherPage(shown[i])),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One teacher's counselling hours, classes and office hours, with rooms.
class TeacherPage extends ConsumerWidget {
  final FacultyMember teacher;
  const TeacherPage(this.teacher, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = facultyWeekProvider(teacher.id);
    final initials = teacher.initials;
    return PageScaffold(
      title: 'Teacher',
      onRefresh: () => ref.refresh(provider.future),
      body: Stacked(
        children: [
          Text(initials == null ? teacher.name : '${teacher.name} ($initials)',
              style: context.text.headlineSmall),
          ref.watch(provider).when(
                loading: () => const LoadingState(label: 'Loading their week…'),
                error: (e, _) => ErrorState(
                  title: 'Couldn’t load this schedule',
                  message: '$e',
                  onRetry: () => ref.invalidate(provider),
                ),
                data: (week) => week.isEmpty
                    ? const EmptyState(
                        icon: AppIcons.faculty,
                        title: 'Nothing scheduled',
                        message: 'UCAM lists no classes or counselling hours '
                            'for this teacher.',
                      )
                    : TwoColumn(
                        spacing: Spacing.xl,
                        left: Stacked(children: [
                          if (week.counselling.isEmpty)
                            const Section(
                              title: 'Counselling hours',
                              child: InfoNote(
                                  icon: AppIcons.time,
                                  text: 'No counselling hours listed.'),
                            )
                          else
                            WeeklySlots(
                                title: 'Counselling hours',
                                slots: week.counselling),
                          if (week.office.isNotEmpty)
                            WeeklySlots(
                                title: 'Office hours', slots: week.office),
                        ]),
                        right: week.classes.isEmpty
                            ? const Section(
                                title: 'Classes',
                                child: InfoNote(
                                    icon: AppIcons.course,
                                    text: 'No classes listed.'),
                              )
                            : WeeklySlots(
                                title: 'Classes', slots: week.classes),
                      ),
              ),
        ],
      ),
    );
  }
}
