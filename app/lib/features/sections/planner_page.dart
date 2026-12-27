import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/resource_view.dart';
import '../schedule/week_math.dart';
import 'image_export.dart';
import 'planner_courses.dart';
import 'planner_state.dart';
import 'planner_wishes.dart';

/// Puts sections of the courses for next trimester on a calendar, picked by hand
/// or suggested by the app.
class PlannerPage extends ConsumerStatefulWidget {
  const PlannerPage({super.key});

  @override
  ConsumerState<PlannerPage> createState() => _PlannerPageState();
}

class _PlannerPageState extends ConsumerState<PlannerPage> {
  /// On a phone: the calendar rather than the courses.
  bool _calendar = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    ref.ensureLoaded([advisingProvider]);
  }

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _suggest() async {
    final wishes = await askWishes(context, ref.read(plannerProvider));
    if (wishes == null || !mounted) return;
    if (ref.read(plannerProvider.notifier).suggest(wishes)) {
      setState(() => _calendar = true);
    } else {
      _say('No section fits. Try fewer days off.');
    }
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    final saved = await _saveImage();
    if (!mounted) return;
    setState(() => _exporting = false);
    _say(saved ? 'Saved as an image.' : 'Couldn’t save the image.');
  }

  /// Draws the week once more outside the screen, wide enough for every day.
  Future<bool> _saveImage() async {
    final key = GlobalKey();
    final plan = ref.read(plannerProvider);
    final width = math.max(900.0, plan.days.length * 150.0);
    final theme = Theme.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -width - 100,
        top: 0,
        width: width,
        child: ExcludeSemantics(
          child: Theme(
            data: theme,
            child: RepaintBoundary(key: key, child: _Picture(plan)),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = key.currentContext?.findRenderObject();
      return boundary is RenderRepaintBoundary &&
          await exportBoundaryPng(boundary,
              filename: 'open-campus-schedule.png');
    } finally {
      entry
        ..remove()
        ..dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(plannerProvider);
    final catalog = ref.watch(sectionCatalogProvider).dataOrNull;
    final wide = Breakpoints.isExpanded(context);

    final courses = ResourceView(
      provider: sectionCatalogProvider,
      loadingLabel: 'Loading the sections…',
      errorTitle: 'Couldn’t load the sections',
      builder: (catalog) => Stacked(
        gap: Spacing.lg,
        children: [
          if (plan.courses.isNotEmpty)
            FilledButton.icon(
              onPressed: _suggest,
              icon: const Icon(AppIcons.suggest, size: 20),
              label: const Text('Suggest a week'),
            ),
          if (plan.missing.isNotEmpty)
            InfoNote(
              tone: StatusTone.warning,
              title: 'No sections for ${listed(plan.missing)}',
              text: 'The list of sections is '
                  '${catalog.trimester == null ? 'older' : 'of ${catalog.trimester}'}'
                  ', so this week isn’t complete.',
            ),
          PlannerCourses(catalog),
          Text(
            'This only plans. Take your seats on UCAM; the numbers here are the '
            'size of a section, not what is left of it.',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );

    return PageScaffold(
      title: 'Schedule planner',
      actions: [
        if (plan.picks.isNotEmpty)
          IconButton(
            tooltip: 'Save as an image',
            onPressed: _exporting ? null : _export,
            icon: _exporting
                ? const ExpressiveLoader(size: 24)
                : const Icon(AppIcons.download),
          ),
      ],
      tabs: wide || catalog == null
          ? null
          : SegmentedControl<bool>(
              value: _calendar,
              onChanged: (v) => setState(() => _calendar = v),
              options: const [
                SegmentOption(false, 'Courses'),
                SegmentOption(true, 'Calendar'),
              ],
            ),
      side: wide && catalog != null ? courses : null,
      sideWidth: 400,
      body: catalog == null || (!wide && !_calendar)
          ? courses
          : const _Calendar(),
    );
  }
}

List<WeekEvent> _events(BuildContext context, Plan plan) => [
      for (final c in plan.courses)
        if (plan.picks[c.formalCode] case final section?)
          for (final (i, slot) in section.schedule.indexed)
            if (slot.weekTime case final time?)
              WeekEvent(
                id: (c.formalCode, i),
                day: time.day,
                start: time.start,
                end: time.end,
                title: c.name ?? c.formalCode,
                details: [
                  'Section ${section.section ?? '?'}',
                  if (section.room != null) 'Room ${section.room}',
                ],
                colors: plannedColors(context, plan, c),
                clash: plan.courses.any((other) =>
                    other != c &&
                    (plan.picks[other.formalCode]?.schedule
                            .any(slot.conflictsWith) ??
                        false)),
              ),
    ];

class _Calendar extends ConsumerWidget {
  const _Calendar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(plannerProvider);
    final clashing = plan.clashing;
    final credits = plan.credits;
    final untimed = [
      for (final c in plan.courses)
        if (plan.picks[c.formalCode]?.schedule.isEmpty ?? false) c,
    ];
    return Stacked(
      gap: Spacing.lg,
      children: [
        if (plan.suggestion != null) _Suggestions(plan),
        if (plan.picks.isEmpty)
          const InfoNote(
            icon: AppIcons.schedule,
            text: 'Choose a section of each course and it appears here.',
          ),
        WeekCalendar(events: _events(context, plan)),
        if (plan.picks.isNotEmpty)
          StatStrip(items: [
            StatBlock(
              label: 'Credits',
              value: credits.toStringAsFixed(credits % 1 == 0 ? 0 : 1),
            ),
            StatBlock(label: 'Days', value: '${plan.days.length}'),
            StatBlock(
              label: 'Clashes',
              value: clashing.isEmpty ? 'None' : '${clashing.length} courses',
              valueColor: clashing.isEmpty
                  ? null
                  : context.palette.tone(StatusTone.danger).ink,
            ),
          ]),
        if (untimed.isNotEmpty)
          Text(
            'Without a fixed time: '
            '${untimed.map((c) => c.name ?? c.formalCode).join(', ')}.',
            style: context.text.bodySmall,
          ),
      ],
    );
  }
}

/// Goes through the suggested weeks, and says what each gives up.
class _Suggestions extends ConsumerWidget {
  final Plan plan;
  const _Suggestions(this.plan);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = plan.suggestion!;
    final planner = ref.read(plannerProvider.notifier);
    final (label, tone) = s.isPerfect
        ? ('Fits everything', StatusTone.success)
        : s.conflictFree
            ? ('No clashes', StatusTone.neutral)
            : ('Has a clash', StatusTone.danger);
    return Panel(
      padding: const EdgeInsets.fromLTRB(
          Spacing.sm, Spacing.sm, Spacing.sm, Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous week',
                onPressed:
                    plan.shown > 0 ? () => planner.show(plan.shown - 1) : null,
                icon: const Icon(AppIcons.chevronLeft),
              ),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Spacing.sm,
                  children: [
                    Text('${plan.shown + 1} of ${plan.suggestions.length}',
                        style: context.text.titleMedium
                            ?.copyWith(fontFeatures: tabularFigures)),
                    StatusBadge(label, tone: tone),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Next week',
                onPressed: plan.shown < plan.suggestions.length - 1
                    ? () => planner.show(plan.shown + 1)
                    : null,
                icon: const Icon(AppIcons.chevron),
              ),
            ],
          ),
          if (s.sacrifices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.md, Spacing.xs, Spacing.md, 0),
              child:
                  Text(s.sacrifices.join('\n'), style: context.text.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// The week as it is saved: the calendar and what each colour is.
class _Picture extends StatelessWidget {
  final Plan plan;
  const _Picture(this.plan);

  @override
  Widget build(BuildContext context) => Material(
        color: context.palette.canvas,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WeekCalendar(events: _events(context, plan)),
              const SizedBox(height: Spacing.lg),
              for (final c in plan.courses)
                if (plan.picks[c.formalCode] case final section?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Spacing.xs),
                    child: Row(
                      children: [
                        StatusDot(plannedColors(context, plan, c).ink,
                            size: 10),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            [
                              c.name ?? c.formalCode,
                              'Section ${section.section ?? '?'}',
                              section.facultyName ?? section.facultyCode ?? '',
                              if (section.room != null) 'Room ${section.room}',
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: context.text.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      );
}
