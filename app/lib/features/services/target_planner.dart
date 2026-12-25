import 'package:flutter/material.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'gpa_inputs.dart';
import 'numeric_input.dart';

/// Target-CGPA planner on the student's own record: only the goal and next
/// trimester's credits are asked for.
class TargetPlannerCard extends StatefulWidget {
  final double currentCgpa;
  final double completedCredits;

  /// False while the CGPA is hidden. The card then says nothing that would give
  /// it away: not the number, the slider's start, or a suggested goal.
  final bool cgpaShown;
  const TargetPlannerCard({
    super.key,
    required this.currentCgpa,
    required this.completedCredits,
    required this.cgpaShown,
  });

  @override
  State<TargetPlannerCard> createState() => _TargetPlannerCardState();
}

class _TargetPlannerCardState extends State<TargetPlannerCard> {
  static const _neutralGoal = 3.5;

  /// The goal the user picked; null until they move the slider.
  double? _target;
  final _nextCredits = TextEditingController(text: '15');

  @override
  void dispose() {
    _nextCredits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.cgpaShown;
    final cgpa = widget.currentCgpa.clamp(0.0, maxGradePoint);
    final sliderMin = shown ? cgpa : 0.0;
    final target = (_target ?? (shown ? cgpa + 0.25 : _neutralGoal))
        .clamp(sliderMin, maxGradePoint);
    final standing = shown ? ' ${widget.currentCgpa.toStringAsFixed(2)}' : '';
    return Section(
      title: 'Target CGPA planner',
      child: _TargetPlannerBody(
        intro: 'Using your live CGPA$standing — set a goal and how many '
            'credits you’ll take next.',
        shownCgpa: shown ? widget.currentCgpa : null,
        target: target,
        sliderMin: sliderMin,
        nextCredits: _nextCredits,
        onTarget: (v) => setState(() => _target = v),
        onCreditsChanged: () => setState(() {}),
        plan: !shown && _target == null
            ? null
            : planNextTrimester(
                currentCgpa: widget.currentCgpa,
                completedCredits: widget.completedCredits,
                nextCredits: clampNonNeg(_nextCredits.text) ?? 0,
                targetCgpa: target,
              ),
      ),
    );
  }
}

/// The same planner for a hand-typed CGPA and completed credits.
class ManualTargetCard extends StatefulWidget {
  const ManualTargetCard({super.key});

  @override
  State<ManualTargetCard> createState() => _ManualTargetCardState();
}

class _ManualTargetCardState extends State<ManualTargetCard> {
  final _current = TextEditingController();
  final _completed = TextEditingController();
  final _nextCredits = TextEditingController(text: '15');
  double _target = 3.50;

  @override
  void dispose() {
    _current.dispose();
    _completed.dispose();
    _nextCredits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = clampCgpa(_current.text);
    final completed = clampNonNeg(_completed.text);
    final ready = current != null && completed != null;
    final target = _target.clamp(current ?? 0.0, maxGradePoint);

    return Section(
      title: 'Target CGPA planner',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StandingFields(
            cgpa: _current,
            completed: _completed,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: Spacing.md),
          if (!ready)
            Text('Enter your current CGPA and completed credits to plan.',
                style: context.text.bodySmall)
          else
            _TargetPlannerBody(
              shownCgpa: current,
              target: target,
              sliderMin: current,
              nextCredits: _nextCredits,
              onTarget: (v) => setState(() => _target = v),
              onCreditsChanged: () => setState(() {}),
              plan: planNextTrimester(
                currentCgpa: current,
                completedCredits: completed,
                nextCredits: clampNonNeg(_nextCredits.text) ?? 0,
                targetCgpa: target,
              ),
            ),
        ],
      ),
    );
  }
}

/// Goal slider, next-trimester credits, and what they take.
class _TargetPlannerBody extends StatelessWidget {
  final String? intro;

  /// The current CGPA, or null while it is hidden.
  final double? shownCgpa;
  final double target;
  final double sliderMin;
  final TextEditingController nextCredits;
  final ValueChanged<double> onTarget;
  final VoidCallback onCreditsChanged;

  /// Null until there is a goal to plan for.
  final NextTrimesterPlan? plan;
  const _TargetPlannerBody({
    this.intro,
    required this.shownCgpa,
    required this.target,
    required this.sliderMin,
    required this.nextCredits,
    required this.onTarget,
    required this.onCreditsChanged,
    required this.plan,
  });

  @override
  Widget build(BuildContext context) {
    final plan = this.plan;
    return FormWidth(
      maxWidth: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (intro != null) ...[
            Text(intro!, style: context.text.bodySmall),
            const SizedBox(height: Spacing.md),
          ],
          Row(
            children: [
              Text('Target CGPA',
                  style: context.text.bodyMedium
                      ?.copyWith(color: context.scheme.onSurfaceVariant)),
              const Spacer(),
              Text(target.toStringAsFixed(2),
                  style: context.text.titleMedium?.copyWith(
                      color: context.palette.accentInk,
                      fontFeatures: tabularFigures)),
            ],
          ),
          if (sliderMin < maxGradePoint)
            Slider(
              value: target,
              min: sliderMin,
              max: maxGradePoint,
              divisions:
                  ((maxGradePoint - sliderMin) * 20).clamp(1, 80).toInt(),
              label: target.toStringAsFixed(2),
              onChanged: onTarget,
            ),
          const SizedBox(height: Spacing.sm),
          TextField(
            controller: nextCredits,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: decimalInput,
            onChanged: (_) => onCreditsChanged(),
            decoration:
                const InputDecoration(labelText: 'Next trimester credits'),
          ),
          const SizedBox(height: Spacing.md),
          if (plan == null)
            const InfoNote(
                text: 'Move the slider to your goal to see the GPA you need.')
          else
            _result(plan),
        ],
      ),
    );
  }

  Widget _result(NextTrimesterPlan plan) {
    if (plan.alreadyAchieved) {
      final current = shownCgpa == null
          ? 'current CGPA'
          : 'current ${shownCgpa!.toStringAsFixed(2)}';
      return InfoNote(
        tone: StatusTone.success,
        icon: AppIcons.success,
        title: 'Already achieved',
        text: 'Your $current already meets this target.',
      );
    }
    if (!plan.achievable) {
      return InfoNote(
        tone: StatusTone.warning,
        icon: AppIcons.warning,
        title: 'Out of reach next trimester',
        text: 'You’d need ${plan.requiredGpa.toStringAsFixed(2)} GPA — above '
            '4.00. The most you can reach next trimester is '
            '${plan.maxReachableCgpa.toStringAsFixed(2)}. Spread it over more '
            'trimesters.',
      );
    }
    final needed = nearestGradeAtOrAbove(plan.requiredGpa);
    return InfoNote(
      tone: StatusTone.success,
      icon: AppIcons.success,
      title: 'Reachable — ${difficultyLabel(plan.requiredGpa)}',
      text: 'You need a ${plan.requiredGpa.toStringAsFixed(2)} GPA '
          '(around ${needed.letter}) next trimester.',
    );
  }
}
