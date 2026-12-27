import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'course_standing.dart';
import 'term_courses.dart';

/// What each grade still takes.
class CourseGoals extends StatelessWidget {
  final CourseStanding standing;

  /// Down to a pass, not only the best few.
  final bool all;
  const CourseGoals(this.standing, {super.key, this.all = false});

  @override
  Widget build(BuildContext context) => RowGroup(
        title: 'To finish with',
        trailing: Text('of the ${formatMarks(standing.left)} marks left'),
        children: [
          for (final g in (all
              ? standing.goals.where((g) => g.grade.point > 0)
              : standing.goals.take(5)))
            ListRow(
              leading: SizedBox(
                width: 28,
                child: Text(g.grade.letter, style: context.text.titleMedium),
              ),
              title: g.needs == 0
                  ? 'Already yours'
                  : 'Get ${formatMarks((g.needs * 2).ceil() / 2)}',
              value: g.needs == 0
                  ? null
                  : '${(g.needs / standing.left * 100).ceil()}%',
            ),
        ],
      );
}
