import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/home_model.dart';
import '../faculty/teacher_list.dart';
import '../profile/profile_button.dart';
import '../sections/planner_page.dart';
import 'degree_page.dart';
import 'gpa_page.dart';
import 'next_term_page.dart';
import 'scholarship_page.dart';
import 'shaped_page.dart';
import 'tuition_page.dart';

/// Everything for the trimester to come: choosing courses and sections, and what
/// they do to the CGPA and the bill.
class PlanPage extends ConsumerWidget {
  const PlanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.palette.tone(StatusTone.accent);
    final advisor = ref.watch(homeProvider).dataOrNull?.advisor;
    void openPlanner() => context.push(const PlannerPage());

    final planner = Panel(
      colors: colors,
      padding: const EdgeInsets.all(Spacing.xl),
      onTap: openPlanner,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Schedule planner',
              style:
                  context.text.headlineSmall?.copyWith(color: colors.onCard)),
          const SizedBox(height: Spacing.xs),
          Text(
            'Put sections on a calendar, see what clashes, or let the app find '
            'the weeks that fit.',
            style: context.text.bodyMedium?.copyWith(color: colors.onCard),
          ),
          const SizedBox(height: Spacing.lg),
          FilledButton(
              onPressed: openPlanner, child: const Text('Plan a week')),
        ],
      ),
    );
    Widget tool(IconData icon, String title, String subtitle, Widget page) =>
        ListRow(
          leading: ShapeIcon(icon, size: 44),
          title: title,
          subtitle: subtitle,
          onTap: () => context.push(page),
        );

    return PageScaffold(
      title: 'Plan',
      actions: const [ProfileButton()],
      body: TwoColumn(
        main: Stacked(
          gap: Spacing.lg,
          children: [
            Reveal(child: planner),
            Reveal(
              index: 1,
              child: RowGroup(children: [
                tool(
                    AppIcons.advising,
                    'Next trimester',
                    'Courses on offer, exam clashes and cost',
                    const NextTermPage()),
              ]),
            ),
            Reveal(
              index: 2,
              child: RowGroup(title: 'Grades', children: [
                tool(
                    AppIcons.gpaTool,
                    'GPA planner',
                    'Where your CGPA is heading, retakes and plans',
                    const GpaPage()),
                tool(
                    AppIcons.shaped,
                    'What shaped your CGPA',
                    'The trimesters, courses and retakes behind it',
                    const ShapedPage()),
                tool(
                    AppIcons.scholarship,
                    'Scholarship',
                    'What the merit scholarship asks for, and where you are',
                    const ScholarshipPage()),
              ]),
            ),
            Reveal(
              index: 3,
              child: RowGroup(title: 'Degree and money', children: [
                tool(
                    AppIcons.degree,
                    'Degree map',
                    'What is done, what is open and what waits',
                    const DegreePage()),
                tool(
                    AppIcons.tuitionTool,
                    'Tuition estimate',
                    'Next trimester, and until you graduate',
                    const TuitionPage()),
              ]),
            ),
          ],
        ),
        side: advisor?.name == null
            ? const SizedBox()
            : Reveal(index: 4, child: _AdvisorCard(advisor!)),
      ),
    );
  }
}

class _AdvisorCard extends StatelessWidget {
  final Advisor advisor;
  const _AdvisorCard(this.advisor);

  @override
  Widget build(BuildContext context) {
    final email = advisor.email, phone = advisor.phone;
    return RowGroup(
      title: 'Your advisor',
      children: [
        ListRow(
          leading: TeacherTile(
              advisor.initial ??
                  advisor.name?.split(' ').last.characters.firstOrNull ??
                  '?',
              size: 44),
          title: advisor.name!,
          subtitle: advisor.room == null ? null : 'Room ${advisor.room}',
        ),
        if (email != null)
          ListRow(
            icon: AppIcons.email,
            title: email,
            external: true,
            onTap: () => openExternal(
                context, Uri(scheme: 'mailto', path: email).toString(),
                failure: 'No email app to open.', schemes: const {'mailto'}),
          ),
        if (phone != null)
          ListRow(
            icon: AppIcons.phone,
            title: phone,
            external: true,
            onTap: () => openExternal(
                context,
                Uri(
                        scheme: 'tel',
                        path: phone.replaceAll(RegExp(r'[^0-9+]'), ''))
                    .toString(),
                failure: 'No phone app to open.',
                schemes: const {'tel'}),
          ),
      ],
    );
  }
}
