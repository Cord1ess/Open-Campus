import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/calendar_model.dart';
import '../academics/calendar_reminders.dart';
import '../academics/date_tile.dart';
import '../academics/google_calendar.dart';
import '../dashboard/dashboard_controller.dart';
import 'schedule_state.dart';

/// Which of UIU's calendars (a trimester and programme) is shown; null is the one
/// that covers today.
final _pickedCalendarProvider = StateProvider.autoDispose<int?>((_) => null);

/// The day picked in the month, if any.
final _pickedDayProvider = StateProvider.autoDispose<DateTime?>((_) => null);

final _monthProvider = StateProvider.autoDispose<DateTime?>((_) => null);

AcademicCalendar? _calendar(WidgetRef ref) {
  final picked = ref.watch(_pickedCalendarProvider);
  return picked == null
      ? ref.watch(currentCalendarProvider)
      : ref
          .watch(academicCalendarProvider)
          .dataOrNull
          ?.calendars
          .elementAtOrNull(picked);
}

/// The calendar shown on the Dates view, for its export.
AcademicCalendar? shownCalendar(WidgetRef ref) => _calendar(ref);

/// The month with UIU's dates on it.
class TermMonth extends ConsumerWidget {
  const TermMonth({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final calendar = _calendar(ref);
    return MonthCalendar(
      month: ref.watch(_monthProvider) ?? today,
      today: today,
      selected: ref.watch(_pickedDayProvider),
      onMonth: (m) => ref.read(_monthProvider.notifier).state = m,
      onDay: (d) {
        final picked = ref.read(_pickedDayProvider.notifier);
        picked.state = picked.state == d ? null : d;
      },
      events: [
        for (final e in calendar?.events ?? const <CalendarEvent>[])
          MonthEvent(
            id: e.id,
            title: e.title,
            start: e.date,
            end: e.endDate ?? e.date,
            colors: context.palette.tone(e.type.tone),
          ),
      ],
    );
  }
}

/// The dates of the picked day, or all that are to come and, folded, the past.
class TermDateList extends ConsumerStatefulWidget {
  const TermDateList({super.key});

  @override
  ConsumerState<TermDateList> createState() => _TermDateListState();
}

class _TermDateListState extends ConsumerState<TermDateList> {
  bool _past = false;

  @override
  Widget build(BuildContext context) {
    final calendars =
        ref.watch(academicCalendarProvider).dataOrNull?.calendars ?? const [];
    final calendar = _calendar(ref);
    if (calendar == null) {
      return const EmptyState(
          icon: AppIcons.calendar, title: 'No calendar published yet');
    }
    final today = ref.watch(todayProvider);
    final day = ref.watch(_pickedDayProvider);
    bool on(CalendarEvent e, DateTime d) =>
        daysBetween(e.date, d) >= 0 && daysBetween(d, e.endDate ?? e.date) >= 0;
    bool over(CalendarEvent e) => daysBetween(e.endDate ?? e.date, today) > 0;

    final upcoming = [
      for (final e in calendar.events)
        if (!over(e)) e
    ];
    final past = [
      for (final e in calendar.events)
        if (over(e)) e
    ];
    final onDay = [
      if (day != null)
        for (final e in calendar.events)
          if (on(e, day)) e,
    ];

    return Stacked(
      children: [
        if (day != null)
          Section(
            title: '${weekdayName(day)}, ${day.day} ${monthShort(day)}',
            trailing: TextButton(
              onPressed: () =>
                  ref.read(_pickedDayProvider.notifier).state = null,
              child: const Text('All dates'),
            ),
            child: onDay.isEmpty
                ? const InfoNote(
                    icon: AppIcons.today, text: 'Nothing on this day.')
                : _events(onDay, open: onDay.length == 1),
          )
        else ...[
          if (upcoming.isEmpty)
            const InfoNote(
                icon: AppIcons.calendar,
                text: 'Every date of this calendar has passed.')
          else
            Section(title: 'Coming up', child: _events(upcoming)),
          if (past.isNotEmpty)
            Section(
              title: 'Past',
              trailing: TextButton(
                onPressed: () => setState(() => _past = !_past),
                child: Text(_past ? 'Hide' : 'Show ${past.length}'),
              ),
              child: _past ? _events(past, past: true) : const SizedBox(),
            ),
        ],
        if (calendars.length > 1)
          DropdownButtonFormField<AcademicCalendar>(
            initialValue: calendar,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Calendar'),
            borderRadius: BorderRadius.circular(Radii.lg),
            items: [
              for (final c in calendars)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                      '${c.term} · ${c.program}${c.revised ? ' (revised)' : ''}',
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (c) {
              if (c == null) return;
              ref.read(_pickedCalendarProvider.notifier).state =
                  calendars.indexOf(c);
              ref.read(_pickedDayProvider.notifier).state = null;
              ref.read(_monthProvider.notifier).state =
                  c.nextEvent?.date ?? c.events.firstOrNull?.date;
            },
          ),
      ],
    );
  }

  Widget _events(List<CalendarEvent> events,
          {bool past = false, bool open = false}) =>
      LazyColumn(
        gap: groupGap,
        chunk: 12,
        itemCount: events.length,
        itemBuilder: (_, i) => GroupSlot(
          index: i,
          count: events.length,
          child: TermDateRow(events[i],
              key: ValueKey(events[i].id), past: past, open: open),
        ),
      );
}

/// "Jul 4 - 6, 2026 · Sat-Mon".
String termDateText(CalendarEvent e) => [
      e.dateText,
      if (e.detail != null && e.detail!.isNotEmpty) e.detail!,
    ].join(' · ');

/// One date; it opens to set a reminder or add it to Google Calendar.
class TermDateRow extends ConsumerWidget {
  final CalendarEvent event;
  final bool past;
  final bool open;
  const TermDateRow(this.event,
      {super.key, this.past = false, this.open = false});

  Future<void> _remind(BuildContext context, WidgetRef ref, bool on) async {
    final reminders = ref.read(calendarRemindersProvider.notifier);
    if (!on) return reminders.disable(event);
    final message = switch (await reminders.enable(event)) {
      ReminderResult.scheduled => null,
      ReminderResult.trackedOnly =>
        'Marked here only: browsers can’t notify you on the day.',
      ReminderResult.permissionDenied => kIsWeb
          ? 'Allow notifications in your browser to get reminders.'
          : 'Turn on notifications to get reminders.',
      ReminderResult.tooLate =>
        'Too late for a reminder: they arrive at 9 AM on the day.',
      ReminderResult.failed => 'Couldn’t set the reminder. Please try again.',
    };
    if (message == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminded = ref.watch(
        calendarRemindersProvider.select((ids) => ids.contains(event.id)));
    return ExpandRow(
      initiallyOpen: open,
      leading: DateTile(event, muted: past),
      title: event.title,
      subtitle: termDateText(event),
      trailing: reminded
          ? Icon(AppIcons.reminderOn,
              size: 18, color: context.palette.tone(StatusTone.accent).ink)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!past)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: reminded,
              title: Text('Remind me', style: context.text.bodyLarge),
              subtitle: const Text(kIsWeb
                  ? 'Marked in the app only'
                  : 'Notification at 9 AM on the day'),
              onChanged: (on) => _remind(context, ref, on),
            ),
          FilledButton.tonalIcon(
            onPressed: () => openExternal(
                context,
                GoogleCalendar.eventUrl(event,
                    calendarName: 'UIU academic calendar')),
            icon: const Icon(AppIcons.calendar, size: 18),
            label: const Text('Add to Google Calendar'),
          ),
        ],
      ),
    );
  }
}
