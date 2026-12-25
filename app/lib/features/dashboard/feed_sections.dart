import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/calendar_model.dart';
import '../academics/calendar_page.dart';
import '../academics/date_tile.dart';
import 'dashboard_controller.dart';
import 'home_model.dart';

/// The next few dates of the academic calendar.
class UpcomingSection extends ConsumerWidget {
  const UpcomingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendar = ref.watch(academicCalendarProvider);
    final cal = calendar.dataOrNull?.defaultCalendar;
    final events = cal?.nextEvents(3) ?? const <CalendarEvent>[];

    final today = ref.watch(todayProvider);
    void openCalendar() => context.push(const CalendarPage());

    final Widget body;
    if (calendar is ResLoading) {
      body = const LoadingState(verticalPadding: Spacing.lg);
    } else if (calendar is ResError) {
      body = const InfoNote(
          icon: AppIcons.offline, text: 'Couldn’t load the academic calendar.');
    } else if (events.isEmpty) {
      body = const InfoNote(text: 'No upcoming events.');
    } else {
      body = RowGroup(
        children: [
          for (final e in events)
            ListRow(
              leading: DateTile(e),
              title: e.title,
              subtitle: e.date.isBefore(today)
                  ? 'Ongoing'
                  : relativeDay(daysBetween(today, e.date)),
              onTap: openCalendar,
            ),
        ],
      );
    }

    return Section(
      title: 'Upcoming',
      trailing:
          TextButton(onPressed: openCalendar, child: const Text('Calendar')),
      child: body,
    );
  }
}

/// The latest UCAM student notices.
class NoticesSection extends ConsumerWidget {
  const NoticesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(noticesProvider);
    if (state is ResLoading) {
      return const Section(
          title: 'Notices', child: LoadingState(verticalPadding: Spacing.lg));
    }
    final notices = state.dataOrNull?.notices ?? const [];
    if (notices.isEmpty) return const SizedBox.shrink();

    return Section(
      title: 'Notices',
      child: RowGroup(
        children: [
          for (final n in notices.take(4))
            ListRow(
              icon: AppIcons.notices,
              hue: Hue.lavender,
              title: n.title ?? 'Notice',
              subtitle: [n.postedBy ?? '', n.when]
                  .where((s) => s.isNotEmpty)
                  .join(' · '),
              chevron: false,
            ),
        ],
      ),
    );
  }
}

/// The student's advisor, with email and call buttons.
class AdvisorSection extends StatelessWidget {
  final Advisor advisor;
  const AdvisorSection(this.advisor, {super.key});

  static final _notDialable = RegExp(r'[^0-9+]');
  static final _spaces = RegExp(r'\s+');

  void _email(BuildContext context, String address) => openExternal(
        context,
        Uri(
          scheme: 'mailto',
          path: address,
          query: 'subject=${Uri.encodeComponent('Advising')}',
        ).toString(),
        schemes: const {'mailto'},
        failure: 'Couldn’t open your email app.',
      );

  void _call(BuildContext context, String number) => openExternal(
        context,
        'tel:${number.replaceAll(_notDialable, '')}',
        schemes: const {'tel'},
        failure: 'Couldn’t open the phone app.',
      );

  static String _initials(String name) {
    final parts = name.trim().split(_spaces).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = context.scheme;
    final email = advisor.email;
    final phone = advisor.phone;
    final hasEmail = email != null && email.isNotEmpty;
    final hasPhone = phone != null && phone.isNotEmpty;
    final room = advisor.room;
    return Section(
      title: 'Academic advisor',
      child: RowGroup(
        children: [
          ListRow(
            leading: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: p.container(Hue.aqua),
                shape: const ExpressiveShapeBorder(ExpressiveShapeKind.cookie),
              ),
              child: Text(advisor.initial ?? _initials(advisor.name!),
                  style: context.text.labelLarge?.copyWith(
                      color: p.onContainer, fontWeight: FontWeight.w700)),
            ),
            title: advisor.name!,
            subtitle: room != null && room.isNotEmpty ? 'Room $room' : null,
            chevron: false,
            trailing: (hasEmail || hasPhone)
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasEmail)
                        CircleButton(
                          icon: AppIcons.email,
                          tooltip: 'Email $email',
                          color: scheme.surfaceContainer,
                          onPressed: () => _email(context, email),
                        ),
                      if (hasEmail && hasPhone)
                        const SizedBox(width: Spacing.sm),
                      if (hasPhone)
                        CircleButton(
                          icon: AppIcons.phone,
                          tooltip: 'Call $phone',
                          color: scheme.surfaceContainer,
                          onPressed: () => _call(context, phone),
                        ),
                    ],
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
