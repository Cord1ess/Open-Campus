import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../finance/bill_page.dart';
import 'attendance_page.dart';
import 'dashboard_controller.dart';
import 'dashboard_widgets.dart';
import 'results_page.dart';

/// Headline figures: CGPA (hidden until revealed), attendance and credits.
class FiguresSection extends ConsumerWidget {
  const FiguresSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider).dataOrNull;
    final results = ref.watch(resultsProvider).dataOrNull;
    final attendance = ref.watch(attendanceProvider).dataOrNull;
    final cgpa = home?.cgpa ??
        results?.latestCgpa ??
        results?.semesters.firstOrNull?.cgpa;
    final att = attendance == null ? null : overallAttendancePct(attendance);
    final credits = home?.completedCredits;

    return Section(
      title: 'At a glance',
      child: StatStrip(items: [
        StatBlock(
          label: 'CGPA',
          value: cgpa?.toStringAsFixed(2) ?? '—',
          secretId: cgpa != null ? Secrets.cgpa : null,
          hue: Hue.mint,
          onTap: () => context.push(const ResultsPage()),
        ),
        StatBlock(
          label: 'Attendance',
          value: att != null ? '${att.toStringAsFixed(0)}%' : '—',
          numeric: att,
          format: (v) => '${v.toStringAsFixed(0)}%',
          hue: att != null && att < 70 ? Hue.rose : Hue.sky,
          onTap: () => context.push(const AttendancePage()),
        ),
        StatBlock(
          label: 'Credits',
          value: credits?.toStringAsFixed(0) ?? '—',
          numeric: credits,
          format: (v) => v.toStringAsFixed(0),
          hue: Hue.peach,
          onTap: () => context.push(const ResultsPage()),
        ),
      ]),
    );
  }
}

/// Tuition: what is due and by when, or a quiet "no dues" row.
class PaymentSection extends ConsumerWidget {
  const PaymentSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final home = ref.watch(homeProvider).dataOrNull;
    if (home == null) return const SizedBox.shrink();
    final hasDue = home.hasDue;
    final cal =
        ref.watch(academicCalendarProvider).dataOrNull?.defaultCalendar;
    final next = cal?.activeInstallment;
    final today = ref.watch(todayProvider);
    final days = next != null ? daysBetween(today, next.deadline) : null;
    final deadlineSoon = days != null && days <= 14;

    void openBill() => context.push(const BillPage());

    if (!hasDue && !deadlineSoon) {
      return RowGroup(
        children: [
          ListRow(
            icon: AppIcons.dues,
            hue: Hue.mint,
            title: 'No dues',
            subtitle: next != null
                ? '${next.ordinalLabel} installment due ${next.dateText}'
                : 'Your tuition account is clear',
            onTap: openBill,
          ),
        ],
      );
    }

    final badge = days == null
        ? null
        : days < 0
            ? 'Overdue'
            : days == 0
                ? 'Due today'
                : 'Due in $days day${days == 1 ? '' : 's'}';

    return Panel(
      hue: days != null && days < 0 ? Hue.rose : Hue.lemon,
      radius: Radii.xl,
      onTap: openBill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Payment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium
                        ?.copyWith(color: p.onContainer)),
              ),
              if (badge != null)
                Flexible(child: StatusBadge(badge, onColored: true)),
            ],
          ),
          const SizedBox(height: Spacing.md),
          Text(hasDue ? 'Amount due' : 'Next installment',
              style: context.text.labelMedium
                  ?.copyWith(color: p.onContainer.withValues(alpha: 0.75))),
          Text(hasDue ? bdt(home.dueAmount) : (next?.dateText ?? '—'),
              style: context.text.headlineMedium?.copyWith(
                  color: p.onContainer, fontFeatures: tabularFigures)),
          if (next != null && hasDue) ...[
            const SizedBox(height: Spacing.xs),
            Text('${next.ordinalLabel} installment · ${next.dateText}',
                style: context.text.bodySmall?.copyWith(color: p.onContainer)),
          ],
          const SizedBox(height: Spacing.lg),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: p.ink,
              foregroundColor: p.onInk,
              minimumSize: const Size(0, 44),
            ),
            onPressed: openBill,
            child: const Text('View bill'),
          ),
        ],
      ),
    );
  }
}
