import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/clock.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/countdown_pill.dart';
import '../../shared/widgets.dart';
import '../common/course_names.dart';
import '../dashboard/home_model.dart';
import 'routine_schedule.dart';

/// "08:30 AM – 09:50 AM", or null when either end is unknown.
String? sessionTime(ClassSession s) =>
    s.start != null && s.end != null ? '${s.start} – ${s.end}' : null;

/// "Section A".
String? sessionSection(ClassSession s) =>
    s.section == null ? null : 'Section ${s.section}';

/// The classes on [day] ("Monday"), earliest first; those without a readable
/// time come last.
List<ClassSession> sessionsOn(List<ClassSession> routine, String day) {
  int start(ClassSession s) => clockMinutes(s.start) ?? 24 * 60;
  return routine.where((s) => s.day == day).toList()
    ..sort((a, b) => start(a).compareTo(start(b)));
}

/// The class to lead with: the one in progress, else the next one.
class ClassNow {
  final ClassSession session;

  /// In progress.
  final bool live;

  /// When it ends if [live], else when it starts.
  final DateTime target;
  const ClassNow(this.session, {required this.live, required this.target});

  static ClassNow? of(List<ClassSession> routine, DateTime now) {
    for (final s in routine) {
      if (!isOngoing(s, now)) continue;
      final (hour, minute) = parseClock(s.end)!; // or it wouldn't be ongoing
      return ClassNow(s,
          live: true,
          target: DateTime(now.year, now.month, now.day, hour, minute));
    }
    final next = nextClass(routine, now);
    return next == null
        ? null
        : ClassNow(next.session, live: false, target: next.start);
  }
}

/// The text of a "next class" card: when it is, the course, and a countdown.
/// Moves on by itself when a class starts or ends.
class NextClassInfo extends ConsumerWidget {
  final List<ClassSession> routine;

  /// Shown when no class is coming up.
  final String emptyKicker;
  final String emptyTitle;
  const NextClassInfo({
    super.key,
    required this.routine,
    required this.emptyKicker,
    required this.emptyTitle,
  });

  static String _kicker(ClassNow lead, DateTime now) {
    if (lead.live) return 'In class now';
    final day = switch (daysBetween(now, lead.target)) {
      final d && (0 || 1) => relativeDay(d),
      _ => weekdayName(lead.target),
    };
    return 'Next class · $day';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final now = ref.watch(minuteProvider);
    final lead = ClassNow.of(routine, now);
    final session = lead?.session;
    final titleStyle =
        context.text.headlineSmall?.copyWith(color: p.onContainer);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (lead != null && lead.live) ...[
              LiveDot(color: p.onContainer, size: 7),
              const SizedBox(width: 2),
            ],
            Flexible(
              child: Text(lead == null ? emptyKicker : _kicker(lead, now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge
                      ?.copyWith(color: p.onContainer.withValues(alpha: 0.75))),
            ),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        if (session != null)
          CourseName(
            code: session.courseCode,
            extra: [sessionTime(session), sessionSection(session)]
                .nonNulls
                .join(' · '),
            color: p.onContainer,
            titleStyle: titleStyle,
            codeStyle: context.text.bodyMedium,
          )
        else
          Text(emptyTitle,
              maxLines: 2, overflow: TextOverflow.ellipsis, style: titleStyle),
        if (lead != null) ...[
          const SizedBox(height: Spacing.lg),
          CountdownPill(
            label: lead.live ? 'Ends in' : 'Starts in',
            target: lead.target,
          ),
        ],
      ],
    );
  }
}
