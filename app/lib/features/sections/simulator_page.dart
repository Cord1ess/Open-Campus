import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/advising_model.dart';
import 'section_catalog_model.dart';
import 'simulator_engine.dart';
import 'simulator_inputs.dart';
import 'simulator_results.dart';

/// Selection Simulator: by default it schedules the courses you pre-advised
/// (marked Taken). You can add more, set faculty priority, preferred hours,
/// days to keep free, and compactness, then Calculate ranked conflict-free
/// combinations — with best-partial options when nothing fits everything.
class SimulatorPage extends StatefulWidget {
  final SectionCatalogData catalog;
  final AdvisingData? advising;

  const SimulatorPage({super.key, required this.catalog, this.advising});

  @override
  State<SimulatorPage> createState() => _SimulatorPageState();
}

class _SimulatorPageState extends State<SimulatorPage> {
  final Map<String, CatalogCourse> _selected = {};
  final Map<String, List<String>> _facultyPrefs = {};

  bool _preferFewerDays = true;
  TimeOfDay? _earliest;
  TimeOfDay? _latest;
  final Set<String> _avoidDays = {};

  List<ScheduleCandidate>? _results;

  @override
  void initState() {
    super.initState();
    for (final c in widget.advising?.taken ?? const <OfferedCourse>[]) {
      final code = c.code;
      if (code == null) continue;
      final found = widget.catalog.courseByCode(code);
      if (found != null) _selected[found.formalCode] = found;
    }
  }

  void _run() {
    final wanted = <CoursePreference>[];
    for (final entry in _selected.entries) {
      wanted.add(CoursePreference(
        formalCode: entry.key,
        course: entry.value,
        preferredFacultyCodes: _facultyPrefs[entry.key] ?? const [],
      ));
    }
    final prefs = SimulatorPreferences(
      preferFewerDays: _preferFewerDays,
      timeWindow: (_earliest != null || _latest != null)
          ? TimeWindow(
              earliestMin:
                  (_earliest?.hour ?? 0) * 60 + (_earliest?.minute ?? 0),
              latestMin: _latest != null
                  ? _latest!.hour * 60 + _latest!.minute
                  : 24 * 60,
            )
          : null,
      avoid: [
        for (final day in _avoidDays)
          AvoidBlock(day: day, startMin: 0, endMin: 24 * 60),
      ],
    );
    final engine = SimulatorEngine(wanted: wanted, prefs: prefs);
    setState(() => _results = engine.build(limit: 12));
  }

  @override
  Widget build(BuildContext context) {
    final selector = CourseSelector(
      catalog: widget.catalog,
      selected: _selected,
      onRemove: (course) => setState(() {
        _selected.remove(course.formalCode);
        _facultyPrefs.remove(course.formalCode);
        _results = null;
      }),
      onAdd: (course) => setState(() {
        _selected[course.formalCode] = course;
        _results = null;
      }),
    );

    final prefs = _selected.isEmpty
        ? null
        : Stacked(children: [
            FacultyPrefsCard(
              selected: _selected,
              facultyPrefs: _facultyPrefs,
              onChanged: () => setState(() => _results = null),
            ),
            TimeAndDayCard(
              earliest: _earliest,
              latest: _latest,
              avoidDays: _avoidDays,
              preferFewerDays: _preferFewerDays,
              onEarliest: (t) => setState(() {
                _earliest = t;
                _results = null;
              }),
              onLatest: (t) => setState(() {
                _latest = t;
                _results = null;
              }),
              onToggleDay: (d, on) => setState(() {
                if (on) {
                  _avoidDays.add(d);
                } else {
                  _avoidDays.remove(d);
                }
                _results = null;
              }),
              onFewerDays: (v) => setState(() {
                _preferFewerDays = v;
                _results = null;
              }),
            ),
          ]);

    return PageScaffold(
      title: 'Schedule Simulator',
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _run,
              icon: const Icon(AppIcons.gpaTool),
              label: Text(_results == null ? 'Calculate' : 'Recalculate'),
            ),
      body: Stacked(
        children: [
          Reveal(
            child: prefs == null
                ? selector
                : TwoColumn(left: selector, right: prefs, ratio: 0.45),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _results == null
                ? const SizedBox(width: double.infinity)
                : Reveal(
                    key: ValueKey(_results),
                    child: SimulatorResults(
                      results: _results!,
                      trimester: widget.catalog.trimester,
                    ),
                  ),
          ),
          // Room so the FAB never covers the last result.
          const SizedBox(height: Spacing.xxl),
        ],
      ),
    );
  }
}
