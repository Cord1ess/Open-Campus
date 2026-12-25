import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import 'schedule_detail_page.dart';
import 'section_widgets.dart';
import 'simulator_engine.dart';

/// The ranked schedules; each opens on its own page.
class SimulatorResults extends StatelessWidget {
  final List<ScheduleCandidate> results;
  final String? trimester;
  const SimulatorResults({super.key, required this.results, this.trimester});

  void _openDetail(BuildContext context, int index) {
    context.push(ScheduleDetailPage(
      candidate: results[index],
      rank: index + 1,
      trimester: trimester,
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return const EmptyState(
        icon: AppIcons.warning,
        title: 'No schedules',
        message: 'None of the selected courses could be scheduled. Try '
            'removing a day-block or a course.',
      );
    }

    final anyPerfect = results.any((r) => r.isPerfect);
    return Section(
      title: '${results.length} schedule${results.length == 1 ? "" : "s"}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            anyPerfect
                ? 'Tap any schedule to see it laid out on a weekly calendar.'
                : 'No schedule satisfies every preference conflict-free. These '
                    'are the closest — tap one to view its calendar and trade-offs.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Spacing.md),
          ResponsiveGrid(
            maxColumns: 2,
            stretch: false,
            children: [
              for (var i = 0; i < results.length; i++)
                _CandidateCard(
                  candidate: results[i],
                  rank: i + 1,
                  onTap: () => _openDetail(context, i),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  final ScheduleCandidate candidate;
  final int rank;
  final VoidCallback? onTap;

  const _CandidateCard({
    required this.candidate,
    required this.rank,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final days = candidate.daysOnCampus.length;
    return Panel(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('$rank',
                  style: context.text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: tabularFigures)),
              const SizedBox(width: Spacing.sm),
              StatusBadge(scheduleLabel(candidate),
                  tone: scheduleTone(candidate)),
              const Spacer(),
              Text(
                days == 0 ? '—' : '$days day${days == 1 ? "" : "s"}',
                style: context.text.labelMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: Spacing.md),
          for (final p in candidate.picks) _PickLine(p),
          if (candidate.sacrifices.isNotEmpty) ...[
            const SizedBox(height: Spacing.sm),
            for (final s in candidate.sacrifices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Text('− $s', style: context.text.bodySmall),
              ),
          ],
          const SizedBox(height: Spacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onTap,
              icon: const Icon(AppIcons.routine, size: 18),
              label: const Text('View calendar'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickLine extends StatelessWidget {
  final PickedSection pick;
  const _PickLine(this.pick);

  @override
  Widget build(BuildContext context) {
    final s = pick.section;
    final unscheduled = s.section == null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CourseName(code: pick.formalCode, title: pick.courseName),
          const SizedBox(height: Spacing.xxs),
          Text(
            unscheduled
                ? 'No section fits your constraints'
                : 'Sec ${s.section} · ${s.facultyName ?? s.facultyCode ?? "TBA"}'
                    ' · ${scheduleSummary(s)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
                color: unscheduled ? context.palette.dangerInk : null),
          ),
        ],
      ),
    );
  }
}
