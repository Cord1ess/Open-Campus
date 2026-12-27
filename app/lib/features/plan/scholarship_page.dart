import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/fees.dart';
import '../../core/domain/term_code.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../finance/fee_sum.dart';
import 'gpa_page.dart';
import 'gpa_state.dart';
import 'grade_outlook.dart';
import 'next_term.dart';
import 'scholarship.dart';

/// The merit scholarship: what it asks for, and how near this trimester is. It
/// never says that someone gets it, since the rank isn't known.
class ScholarshipPage extends StatelessWidget {
  const ScholarshipPage({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'Scholarship',
        body: ResourceView(
          provider: courseHistoryProvider,
          loadingLabel: 'Loading your courses…',
          errorTitle: 'Couldn’t load your courses',
          builder: (_) => const _Scholarship(),
        ),
      );
}

class _Scholarship extends ConsumerWidget {
  const _Scholarship();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(transcriptProvider)!.history;
    final past = ScholarshipTerm.of(history);
    return TwoColumn(
      sideWidth: 400,
      sideOnTop: true,
      side: const Stacked(gap: Spacing.lg, children: [
        Reveal(child: _Now()),
        Reveal(index: 1, child: _Admission()),
      ]),
      main: Stacked(children: [
        const Reveal(index: 1, child: _Conditions()),
        const Reveal(index: 2, child: _Shares()),
        if (past.isNotEmpty) Reveal(index: 3, child: _Past(past)),
      ]),
    );
  }
}

/// The credits of the running courses.
double _creditsNow(WidgetRef ref) => ref
    .watch(runningCoursesProvider)
    .fold(0, (sum, c) => sum + c.course.credit!);

/// This trimester's GPA and credits, as far as they can be known.
class _Now extends ConsumerWidget {
  const _Now();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(runningCoursesProvider);
    final term = ref.watch(outlookProvider).term;
    final loading = running.any((c) => c.marks.isLoading);
    final range = term == null ? null : (term.low, term.high);
    return Panel(
      colors: context.palette.tone(StatusTone.accent),
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatBlock(
            label: 'GPA this trimester, if it goes on like this',
            value: term?.likely.toStringAsFixed(2) ?? '—',
            large: true,
            note: running.isEmpty
                ? 'You have no courses running'
                : range == null
                    ? loading
                        ? 'Loading the marks…'
                        : 'No marks yet to go by'
                    : 'From ${range.$1.toStringAsFixed(2)} if it goes worse '
                        'to ${range.$2.toStringAsFixed(2)} if it goes better',
          ),
          const SizedBox(height: Spacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatBlock(
                  label: 'It takes',
                  value: scholarshipGpa.toStringAsFixed(2),
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: StatBlock(
                  label: 'Credits',
                  value: credits(_creditsNow(ref)),
                  note: 'of at least ${credits(scholarshipCredits)}',
                ),
              ),
            ],
          ),
          if (running.isNotEmpty) ...[
            const SizedBox(height: Spacing.lg),
            FilledButton.icon(
              onPressed: () => context.push(const GpaPage()),
              icon: const Icon(AppIcons.gpaTool, size: 20),
              label: const Text('Change the grades you expect'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Whether the rules are for this student.
class _Admission extends ConsumerWidget {
  const _Admission();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roll = ref.watch(homeProvider.select((s) => s.dataOrNull?.roll));
    return switch (hasScholarshipRules(roll)) {
      true => const InfoNote(
          title: 'This is not a promise',
          text: 'UIU ranks everyone in your programme by GPA. That rank is not '
              'on UCAM, so nobody can see yet who gets it.',
        ),
      false => InfoNote(
          tone: StatusTone.warning,
          icon: AppIcons.warning,
          title: 'Other rules may apply to you',
          text: 'These are for students admitted in Spring 2025 or later. You '
              'were admitted in ${termName(admissionTerm(roll)!)}, so ask UIU '
              'which rules are yours.',
        ),
      null => const InfoNote(
          title: 'Check that these rules are yours',
          text: 'They are for students admitted in Spring 2025 or later. When '
              'you were admitted is not known here.',
        ),
    };
  }
}

/// The conditions one by one, with what is known about each.
class _Conditions extends ConsumerWidget {
  const _Conditions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final term = ref.watch(outlookProvider).term;
    final now = _creditsNow(ref);
    final enough = now >= scholarshipCredits;
    Widget row((IconData, StatusTone, String) state, String title,
            String subtitle) =>
        ListRow(
          leading: Icon(state.$1,
              size: 22, color: context.palette.tone(state.$2).ink),
          title: title,
          subtitle: subtitle,
          trailing: Text(state.$3,
              textAlign: TextAlign.end, style: context.text.titleSmall),
        );
    const unknown = (AppIcons.info, StatusTone.neutral, 'Not known');
    return RowGroup(
      title: 'What it asks for',
      children: [
        row(
          switch (term == null ? null : LineReach.of(term, scholarshipGpa)) {
            null => unknown,
            LineReach.safe => (AppIcons.success, StatusTone.success, 'Safe'),
            LineReach.likely => (
                AppIcons.success,
                StatusTone.success,
                'Likely'
              ),
            LineReach.possible => (
                AppIcons.warning,
                StatusTone.warning,
                'Possible'
              ),
            LineReach.beyond => (
                AppIcons.error,
                StatusTone.danger,
                'Not in sight'
              ),
          },
          'A GPA of ${scholarshipGpa.toStringAsFixed(2)}',
          term == null
              ? 'In the trimester just before'
              : 'You are at ${term.likely.toStringAsFixed(2)}, '
                  '${signed(term.likely - scholarshipGpa)}',
        ),
        row(
          now == 0
              ? unknown
              : enough
                  ? (AppIcons.success, StatusTone.success, 'Enough')
                  : (AppIcons.error, StatusTone.danger, 'Too few'),
          '${credits(scholarshipCredits)} credits',
          enough
              ? 'A course you withdraw from no longer counts'
              : 'In the same trimester',
        ),
        row(unknown, 'A place in the top 10%',
            'Of your programme, by the GPA of the trimester'),
        row((AppIcons.info, StatusTone.neutral, ''), 'No “I” grade',
            'An incomplete course loses it'),
      ],
    );
  }
}

class _Shares extends StatelessWidget {
  const _Shares();

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowGroup(
            title: 'What it pays',
            trailing: const Text('of your tuition'),
            children: [
              for (final (who, share) in scholarshipShares)
                ListRow(title: who, value: share),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.xs, Spacing.sm, Spacing.xs, 0),
            child: Text(
                'For the next trimester only. It doesn’t cover the trimester '
                'fee, retakes, or project, thesis and internship courses.',
                style: context.text.bodySmall),
          ),
        ],
      );
}

/// Every finished trimester against the GPA and the credits.
class _Past extends StatelessWidget {
  final List<ScholarshipTerm> terms;
  const _Past(this.terms);

  @override
  Widget build(BuildContext context) {
    final met = terms.where((t) => t.met).length;
    return RowGroup(
      title: 'Your past trimesters',
      trailing: Text('$met of ${terms.length} met both'),
      children: [
        for (final t in terms)
          ListRow(
            leading: Icon(t.met ? AppIcons.success : AppIcons.remove,
                size: 22,
                color: t.met
                    ? context.palette.tone(StatusTone.success).ink
                    : context.scheme.onSurfaceVariant),
            title: t.result.name,
            subtitle: [
              '${credits(t.result.credits)} credits',
              if (t.met)
                'GPA and credits met'
              else ...[
                if (!t.hasGpa) 'GPA below ${scholarshipGpa.toStringAsFixed(2)}',
                if (!t.hasCredits) 'too few credits',
                if (t.incomplete) 'an incomplete course',
              ],
            ].join(' · '),
            value: t.result.gpa.toStringAsFixed(2),
          ),
      ],
    );
  }
}
