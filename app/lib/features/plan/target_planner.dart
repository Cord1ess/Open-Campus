import 'package:flutter/material.dart';

import '../../core/domain/grading.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'numeric_input.dart';

/// What next trimester takes to reach a CGPA: only the goal and the credits are
/// asked for.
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
    return Section(
      title: 'Reach a goal',
      child: _TargetPlannerBody(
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

/// Goal slider, next-trimester credits, and what they take.
class _TargetPlannerBody extends StatelessWidget {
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
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('CGPA you want',
                    style: context.text.bodyMedium
                        ?.copyWith(color: context.scheme.onSurfaceVariant)),
              ),
              Text(target.toStringAsFixed(2),
                  style: context.text.headlineSmall
                      ?.copyWith(fontFeatures: tabularFigures)),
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
