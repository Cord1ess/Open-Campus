import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import 'calendar_model.dart';
import 'calendar_reminders.dart';
import 'date_tile.dart';
import 'google_calendar.dart';
import 'ics_export.dart';

const _title = 'Academic Calendar';

/// Academic calendar — live from UIU (scraped server-side). Each term/program
/// has its own calendar; events are listed upcoming-first. Tap an event to see
/// details, set a reminder, or add it to Google Calendar. The whole calendar can
/// be exported as an .ics file.
class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  int? _selected; // index into the calendars list; null = auto default
  CalendarEvent? _selectedEvent; // desktop: event shown in the right panel

  /// Set after the first frame with data: rows scrolled to later don't wait
  /// for their turn in the entrance.
  bool _entered = false;

  Future<void> _setReminder(CalendarEvent e, bool on) async {
    final reminders = ref.read(calendarRemindersProvider.notifier);
    if (!on) return reminders.disable(e);
    final message = switch (await reminders.enable(e)) {
      ReminderResult.scheduled => null,
      ReminderResult.trackedOnly =>
        'Reminder saved in the app. Browsers can’t notify you on the day.',
      ReminderResult.permissionDenied => kIsWeb
          ? 'Allow notifications in your browser to get reminders.'
          : 'Enable notifications to get reminders.',
      ReminderResult.tooLate =>
        'Too late for a reminder: they arrive at 9am on the day.',
      ReminderResult.failed => 'Couldn’t set the reminder. Please try again.',
    };
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _addToGoogle(CalendarEvent e, String calName) => openExternal(
      context, GoogleCalendar.eventUrl(e, calendarName: calName));

  /// Export the whole calendar as an .ics (download on web, OS hand-off on
  /// mobile). The file is strictly RFC 5545–compliant.
  Future<void> _exportAll(List<CalendarEvent> events, String calName) async {
    final ok = await exportIcs(events, calendarName: calName);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Calendar exported — open the .ics file to import it.'
          : 'Couldn’t export here. Tap an event and use '
              '“Add to Google Calendar” to add it directly.'),
    ));
  }

  /// Bottom sheet with event details, reminder toggle, and add-to-Google.
  void _showEvent(CalendarEvent e, String calName) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding:
              const EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, Spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _EventHeader(e),
              const SizedBox(height: Spacing.lg),
              if (!e.isPast)
                _ReminderSwitch(
                  event: e,
                  onChanged: (on) {
                    _setReminder(e, on);
                    Navigator.of(sheetCtx).pop();
                  },
                ),
              const SizedBox(height: Spacing.sm),
              FormWidth(
                child: SizedBox(
                  width: double.infinity,
                  child: _GoogleButton(onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _addToGoogle(e, calName);
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return switch (ref.watch(academicCalendarProvider)) {
      ResLoading() => const PageScaffold(
        title: _title,
        body: LoadingState(label: 'Loading the academic calendar…'),
      ),
      ResError() => PageScaffold(
        title: _title,
        body: ErrorState(
          title: 'Couldn’t load the calendar',
          message: 'Check your connection and try again.',
          onRetry: () => ref.refreshAll([academicCalendarProvider]),
        ),
      ),
      ResData(:final loaded) => _body(context, loaded.data),
    };
  }

  Widget _body(BuildContext context, AcademicCalendarData data) {
    if (!_entered) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _entered = true);
    }
    // Which events are past depends on the date.
    final today = ref.watch(todayProvider);
    final reminders = ref.watch(calendarRemindersProvider);
    final cals = data.calendars;
    if (cals.isEmpty) {
      return const PageScaffold(
        title: _title,
        body: EmptyState(
            icon: AppIcons.calendar, title: 'No calendars published yet'),
      );
    }

    final defaultCal = data.defaultCalendar;
    final idx = _selected ??
        (defaultCal != null ? cals.indexOf(defaultCal) : 0)
            .clamp(0, cals.length - 1);
    final cal = cals[idx];
    final calName = '${cal.term} · ${cal.program}';

    // Upcoming first (ascending), then past — flattened with headers so the
    // phone list can render lazily.
    final upcoming = cal.events.where((e) => !e.isPast).toList();
    final past = cal.events.where((e) => e.isPast).toList();
    final rows = <_Row>[
      if (upcoming.isNotEmpty) const _Row.header('Upcoming'),
      for (final e in upcoming) _Row.event(e),
      if (past.isNotEmpty) const _Row.header('Past'),
      for (final e in past) _Row.event(e, past: true),
    ];

    final wide = Breakpoints.isExpanded(context);

    // Focal figures: how many events are ahead, how soon the next one is, and
    // how many reminders are set in this calendar.
    final nextDays =
        upcoming.isEmpty ? null : daysBetween(today, upcoming.first.date);
    final reminderCount =
        cal.events.where((e) => reminders.contains(e.id)).length;
    final figures = StatStrip(items: [
      StatBlock(
        label: 'Upcoming',
        value: '${upcoming.length}',
        numeric: upcoming.length.toDouble(),
        format: (v) => v.toStringAsFixed(0),
        hue: Hue.lavender,
      ),
      StatBlock(
        label: 'Next event',
        value: nextDays == null
            ? '—'
            : nextDays <= 0
                ? 'Today'
                : nextDays == 1
                    ? 'Tomorrow'
                    : 'In $nextDays d',
        note: upcoming.isEmpty ? null : upcoming.first.title,
        hue: Hue.peach,
      ),
      StatBlock(
        label: 'Reminders',
        value: '$reminderCount',
        hue: Hue.mint,
      ),
    ]);

    final picker = _CalendarPicker(
      calendars: cals,
      selected: idx,
      onSelect: (i) => setState(() {
        _selected = i;
        _selectedEvent = null;
      }),
    );
    final export = OutlinedButton.icon(
      onPressed: () => _exportAll(cal.events, calName),
      icon: const Icon(AppIcons.download, size: 18),
      label: const Text('Export calendar (.ics)'),
    );
    final controls = wide
        ? Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: Breakpoints.formMaxWidth),
                    child: picker,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.lg),
              export,
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FormWidth(child: picker),
              const SizedBox(height: Spacing.md),
              export,
            ],
          );

    if (wide) {
      // Desktop: event list left, detail panel right.
      return PageScaffold(
        title: _title,
        body: Stacked(
          children: [
            Reveal(child: figures),
            Reveal(index: 1, child: controls),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: LazyColumn(
                    chunk: 16,
                    itemCount: rows.length,
                    itemBuilder: (_, i) =>
                        _rowWidget(rows, i, calName, reminders),
                  ),
                ),
                const SizedBox(width: Spacing.xl),
                Expanded(
                  flex: 2,
                  child: AnimatedSwitcher(
                    duration: Motion.medium,
                    child: _DetailPanel(
                      key: ValueKey(_selectedEvent?.id),
                      event: _selectedEvent,
                      onToggleReminder: (on) =>
                          _setReminder(_selectedEvent!, on),
                      onAddToGoogle: () =>
                          _addToGoogle(_selectedEvent!, calName),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Phone: lazy list; detail opens in a bottom sheet.
    return PageScaffold(
      title: _title,
      slivers: [
        SliverToBoxAdapter(child: Reveal(child: figures)),
        const SliverToBoxAdapter(child: SizedBox(height: Spacing.xl)),
        SliverToBoxAdapter(child: Reveal(index: 1, child: controls)),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (_, i) => _rowWidget(rows, i, calName, reminders),
        ),
      ],
    );
  }

  /// One row (section heading or event). Event rows are separated by hairlines;
  /// headings carry the section gap above them. On desktop, tapping selects the
  /// event into the right panel; on phones it opens the bottom sheet.
  Widget _rowWidget(
      List<_Row> rows, int i, String calName, Set<String> reminders) {
    final row = rows[i];
    if (row.header != null) {
      return Padding(
        padding: EdgeInsets.only(top: i == 0 ? Spacing.xs : Spacing.xl),
        child: SectionHeading(title: row.header!),
      );
    }
    final e = row.event!;
    final wide = Breakpoints.isExpanded(context);
    final prevIsEvent = i > 0 && rows[i - 1].event != null;
    final nextIsEvent = i + 1 < rows.length && rows[i + 1].event != null;
    final selected = wide && _selectedEvent?.id == e.id;
    // Consecutive events read as one white rounded card: round the first and
    // last row of each run.
    const r = Radius.circular(Radii.lg);
    final radius = BorderRadius.vertical(
      top: prevIsEvent ? Radius.zero : r,
      bottom: nextIsEvent ? Radius.zero : r,
    );
    final tile = Material(
      color: selected ? context.palette.container(Hue.peach) : context.scheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (prevIsEvent)
            const Divider(
                height: 1, indent: Spacing.lg + 4, endIndent: Spacing.lg + 4),
          ListRow(
            leading: DateTile(e, muted: row.past),
            title: e.title,
            subtitle: _subtitle(e),
            muted: row.past,
            chevron: !wide,
            trailing: reminders.contains(e.id)
                ? Icon(AppIcons.reminderOn,
                    size: 18, color: context.palette.accentInk)
                : null,
            onTap: () {
              if (wide) {
                setState(() => _selectedEvent = e);
              } else {
                _showEvent(e, calName);
              }
            },
          ),
        ],
      ),
    );
    return Reveal(index: _entered ? 0 : i.clamp(0, 10) + 2, child: tile);
  }
}

String _subtitle(CalendarEvent e) {
  final detail = e.detail != null && e.detail!.isNotEmpty ? e.detail! : null;
  return [e.dateText, if (detail != null) detail].join(' · ');
}

/// A flattened row: either a section header or an event.
class _Row {
  final String? header;
  final CalendarEvent? event;
  final bool past;
  const _Row.header(this.header)
      : event = null,
        past = false;
  const _Row.event(this.event, {this.past = false}) : header = null;
}

/// Dropdown to choose which calendar (term + program) to view.
class _CalendarPicker extends StatelessWidget {
  final List<AcademicCalendar> calendars;
  final int selected;
  final ValueChanged<int> onSelect;
  const _CalendarPicker({
    required this.calendars,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: selected,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Calendar',
        prefixIcon: Icon(AppIcons.calendar),
      ),
      items: [
        for (var i = 0; i < calendars.length; i++)
          DropdownMenuItem(
            value: i,
            child: Text(
              '${calendars[i].term} · ${calendars[i].program}'
              '${calendars[i].revised ? ' (Revised)' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (i) => i != null ? onSelect(i) : null,
    );
  }
}

/// Date column + title + date line, shared by the sheet and the detail panel.
class _EventHeader extends StatelessWidget {
  final CalendarEvent e;
  const _EventHeader(this.e);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DateTile(e),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.title, style: context.text.titleMedium),
              const SizedBox(height: Spacing.xxs),
              Text(_subtitle(e), style: context.text.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Remind me", on while a reminder is set for [event].
class _ReminderSwitch extends ConsumerWidget {
  final CalendarEvent event;
  final ValueChanged<bool> onChanged;
  const _ReminderSwitch({required this.event, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: ref.watch(calendarRemindersProvider
            .select((ids) => ids.contains(event.id))),
        title: const Text('Remind me'),
        subtitle: const Text(kIsWeb
            ? 'Marked here in the app only'
            : 'Notification at 9am on the day'),
        onChanged: onChanged,
      );
}

class _GoogleButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _GoogleButton({required this.onPressed});

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: onPressed,
        icon: const Icon(AppIcons.calendar, size: 18),
        label: const Text('Add to Google Calendar'),
      );
}

/// Desktop right-hand panel: details of the selected event with reminder +
/// add-to-Google actions. Shows an empty state until an event is picked.
class _DetailPanel extends StatelessWidget {
  final CalendarEvent? event;
  final ValueChanged<bool> onToggleReminder;
  final VoidCallback onAddToGoogle;
  const _DetailPanel({
    super.key,
    required this.event,
    required this.onToggleReminder,
    required this.onAddToGoogle,
  });

  @override
  Widget build(BuildContext context) {
    final e = event;
    return Panel(
      child: e == null
          ? const EmptyState(
              icon: AppIcons.upcoming,
              title: 'Select an event',
              message: 'Pick an event to set a reminder or add it to your '
                  'calendar.',
              compact: true,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _EventHeader(e),
                const SizedBox(height: Spacing.lg),
                if (!e.isPast) ...[
                  _ReminderSwitch(event: e, onChanged: onToggleReminder),
                  const SizedBox(height: Spacing.sm),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: _GoogleButton(onPressed: onAddToGoogle),
                ),
              ],
            ),
    );
  }
}
