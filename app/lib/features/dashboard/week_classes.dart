import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/class_routine_page.dart';
import '../academics/next_class.dart';
import '../academics/routine_schedule.dart';
import '../common/course_names.dart';
import 'dashboard_controller.dart';
import 'home_model.dart';

const _classHues = [
  Hue.peach,
  Hue.sky,
  Hue.pink,
  Hue.mint,
  Hue.lemon,
  Hue.lavender
];

/// This week's days, and the picked day's classes as colour cards.
class WeekClasses extends ConsumerStatefulWidget {
  /// Entrance order of the first of the two blocks (see [Reveal.index]).
  final int revealIndex;
  const WeekClasses({super.key, required this.revealIndex});

  @override
  ConsumerState<WeekClasses> createState() => _WeekClassesState();
}

class _WeekClassesState extends ConsumerState<WeekClasses> {
  /// The day the user picked; null follows today, also past midnight.
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final routine =
        ref.watch(homeProvider.select((s) => s.dataOrNull?.routine));
    // UIU weeks start on Saturday.
    final intoWeek = (today.weekday - DateTime.saturday) % 7;
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(today.year, today.month, today.day - intoWeek + i),
    ];
    final selected = days.contains(_picked) ? _picked! : today;
    final name = weekdayName(selected);

    return Stacked(children: [
      Reveal(
        index: widget.revealIndex,
        child: _DayStrip(
          days: days,
          today: today,
          selected: selected,
          routine: routine ?? const [],
          onSelect: (d) => setState(() => _picked = d == today ? null : d),
        ),
      ),
      Reveal(
        index: widget.revealIndex + 1,
        child: Section(
          title: selected == today ? 'Your classes today' : 'Classes on $name',
          trailing: TextButton(
            onPressed: () => context.push(const ClassRoutinePage()),
            child: const Text('Routine'),
          ),
          child: routine == null
              ? const LoadingState(verticalPadding: Spacing.lg)
              : _DayClasses(day: name, sessions: sessionsOn(routine, name)),
        ),
      ),
    ]);
  }
}

class _DayStrip extends StatelessWidget {
  final List<DateTime> days;
  final DateTime today;
  final DateTime selected;
  final List<ClassSession> routine;
  final ValueChanged<DateTime> onSelect;
  const _DayStrip({
    required this.days,
    required this.today,
    required this.selected,
    required this.routine,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final classDays = {for (final s in routine) s.day};
    return LayoutBuilder(builder: (context, c) {
      const gap = 6.0;
      final width = ((c.maxWidth - gap * 6) / 7).clamp(36.0, 72.0);
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final d in days)
            _DayChip(
              width: width,
              label: shortDay(weekdayName(d)),
              date: d.day,
              selected: d == selected,
              isToday: d == today,
              hasClasses: classDays.contains(weekdayName(d)),
              onTap: () => onSelect(d),
            ),
        ],
      );
    });
  }
}

class _DayChip extends StatelessWidget {
  final double width;
  final String label;
  final int date;
  final bool selected;
  final bool isToday;
  final bool hasClasses;
  final VoidCallback onTap;
  const _DayChip({
    required this.width,
    required this.label,
    required this.date,
    required this.selected,
    required this.isToday,
    required this.hasClasses,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final ink = context.palette.ink;
    final onInk = context.palette.onInk;
    final fg = selected ? onInk : scheme.onSurface;
    final sub =
        selected ? onInk.withValues(alpha: 0.75) : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label $date${hasClasses ? ', has classes' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: AnimatedContainer(
          duration: Motion.fast,
          width: width,
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
          decoration: BoxDecoration(
            color: selected ? ink : scheme.surface,
            borderRadius: BorderRadius.circular(Radii.md),
            border: isToday && !selected
                ? Border.all(color: ink, width: 1.5)
                : null,
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: hasClasses
                        ? (selected ? onInk : ink)
                        : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 6),
                Text(label,
                    style: context.text.labelSmall?.copyWith(color: sub)),
                const SizedBox(height: 2),
                Text('$date',
                    style: context.text.titleMedium?.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One day's classes: a bento of tall and small cards.
class _DayClasses extends StatelessWidget {
  final String day;
  final List<ClassSession> sessions;
  const _DayClasses({required this.day, required this.sessions});

  Widget _card(int i, {required bool tall}) => _ClassCard(
        session: sessions[i],
        hue: _classHues[i % _classHues.length],
        tall: tall,
      );

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) {
      return Panel(
        child: Row(
          children: [
            const ShapeIcon(AppIcons.today,
                hue: Hue.mint, shape: ExpressiveShapeKind.flower, size: 52),
            const SizedBox(width: Spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No classes', style: context.text.titleMedium),
                  Text('Nothing scheduled on $day.',
                      style: context.text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (sessions.length == 1) return _card(0, tall: false);
    if (sessions.length == 2) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _card(0, tall: true)),
            const SizedBox(width: Spacing.md),
            Expanded(child: _card(1, tall: true)),
          ],
        ),
      );
    }
    final rest = [for (var i = 3; i < sessions.length; i++) i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 300,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _card(0, tall: true)),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _card(1, tall: false)),
                    const SizedBox(height: Spacing.md),
                    Expanded(child: _card(2, tall: false)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          ResponsiveGrid(
            columns: 2,
            spacing: Spacing.md,
            runSpacing: Spacing.md,
            children: [for (final i in rest) _card(i, tall: false)],
          ),
        ],
      ],
    );
  }
}

class _ClassCard extends ConsumerWidget {
  final ClassSession session;
  final Hue hue;
  final bool tall;
  const _ClassCard({
    required this.session,
    required this.hue,
    required this.tall,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = session;
    final live = ref.watch(minuteProvider.select((now) => isOngoing(s, now)));
    final time =
        s.start != null && s.end != null ? '${s.start}\n${s.end}' : null;
    return Panel(
      hue: hue,
      radius: Radii.lg,
      padding: const EdgeInsets.all(Spacing.lg + 2),
      onTap: () => context.push(const ClassRoutinePage()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: tall ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Wrap(
            spacing: Spacing.xs,
            runSpacing: Spacing.xs,
            children: [
              if (s.section != null)
                StatusBadge('Sec ${s.section}', onColored: true),
              if (live)
                Container(
                  padding: const EdgeInsets.fromLTRB(4, 2, 10, 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(Radii.full),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    LiveDot(color: p.onContainer, size: 6),
                    Text('Now',
                        style: context.text.labelMedium?.copyWith(
                            color: p.onContainer, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ],
          ),
          SizedBox(height: tall ? Spacing.lg : Spacing.md),
          CourseName(
            code: s.courseCode,
            maxLines: tall ? 3 : 2,
            color: p.onContainer,
            titleStyle:
                tall ? context.text.titleLarge : context.text.titleMedium,
          ),
          if (tall) const Spacer() else const SizedBox(height: Spacing.sm),
          if (time != null)
            Text(time,
                style: context.text.bodyMedium?.copyWith(
                    color: p.onContainer, fontFeatures: tabularFigures)),
        ],
      ),
    );
  }
}
