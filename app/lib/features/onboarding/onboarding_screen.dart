import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../common/app_preview.dart';
import '../common/launch_layout.dart';

/// First-run walkthrough: what the app shows, where that comes from and what
/// happens to it, and what else it does. Each step is a picture on the stage
/// with a few words in the card, and the login screen carries on from there.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

typedef _Step = ({
  StatusTone tone,
  Widget Function(Size size) picture,
  String title,
  String body,
});

Widget _day(Size size) => DayPreview(size);

final _steps = <_Step>[
  (
    tone: StatusTone.accent,
    picture: _day,
    title: 'UCAM, made clear',
    body: 'Open Campus is a cleaner window into your UCAM portal: your '
        'results, attendance, routine and dues, clearly organised. It is an '
        'independent, unofficial app.',
  ),
  (
    tone: StatusTone.info,
    picture: PathPreview.new,
    title: 'Your data stays yours',
    body: 'You sign in with your own UCAM account. Everything is fetched live '
        'from it, and our servers keep none of it. Your password is never '
        'saved.',
  ),
  (
    tone: StatusTone.accent,
    picture: WeekPreview.new,
    title: 'Everything in one place',
    body: 'See your week and your teachers’ counselling hours on one '
        'calendar, follow your marks, and plan the next trimester.',
  ),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  /// The step the pictures are sliding to; what they pass on the way is not one.
  int? _target;

  bool get _last => _index == _steps.length - 1;

  void _go(int index) {
    if (index >= _steps.length) return widget.onDone();
    if (index < 0) return;
    // The words follow at once; the pictures slide after them. Without a stage
    // there is nothing to slide.
    setState(() => _index = index);
    if (!_controller.hasClients) return;
    if (reduceMotion(context)) {
      _controller.jumpToPage(index);
    } else {
      _target = index;
      _controller
          .animateToPage(index,
              duration: Motion.spatialTime, curve: Motion.settle)
          .whenComplete(() {
        if (_target == index) _target = null;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = LaunchLayout.isWide(context);
    return LaunchLayout(
      tone: _steps[_index].tone,
      step: _index,
      stage: (context, size) => PageView(
        // Stays at the step when the phone is turned.
        key: const PageStorageKey('onboarding'),
        controller: _controller,
        onPageChanged: (i) {
          if (_target == null) setState(() => _index = i);
        },
        children: [
          for (final s in _steps)
            Padding(
              padding: EdgeInsets.all(size.shortestSide < 300
                  ? Spacing.md
                  : size.shortestSide < 480
                      ? Spacing.xl
                      : size.shortestSide < 900
                          ? Spacing.xxl
                          : 48),
              child:
                  LayoutBuilder(builder: (context, c) => s.picture(c.biggest)),
            ),
        ],
      ),
      action: SizedBox(
        height: 48,
        // Keeps the bar as it is on the last step.
        child: _last
            ? null
            : TextButton(onPressed: widget.onDone, child: const Text('Skip')),
      ),
      body: _words(context, wide),
      footer: _controls(wide),
    );
  }

  /// The words of the step, with room for the longest ones.
  Widget _words(BuildContext context, bool wide) {
    Widget words(_Step s) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(s.title, style: context.text.headlineMedium),
            ),
            const SizedBox(height: Spacing.sm),
            Text(s.body,
                style: context.text.bodyLarge
                    ?.copyWith(color: context.scheme.onSurfaceVariant)),
          ],
        );
    return GestureDetector(
      // The words can be swiped like the picture.
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200 && !_last) _go(_index + 1);
        if (v > 200) _go(_index - 1);
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Dots(count: _steps.length, index: _index),
              const SizedBox(width: Spacing.md),
              Text('${_index + 1} of ${_steps.length}',
                  style: context.text.labelMedium
                      ?.copyWith(color: context.scheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: Spacing.lg),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Stack(
              children: [
                for (final s in _steps)
                  Visibility(
                    visible: false,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: words(s),
                  ),
                Semantics(
                  liveRegion: true,
                  child: Reveal(
                    key: ValueKey(_index),
                    child: words(_steps[_index]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A button across the card on a phone, where a thumb is; one of its own size
  /// where a mouse is, with a way back.
  Widget _controls(bool wide) {
    final next = FilledButton(
      onPressed: () => _go(_index + 1),
      style: FilledButton.styleFrom(minimumSize: const Size(120, 52)),
      child: Text(_last ? 'Get started' : 'Next'),
    );
    if (!wide && Breakpoints.isCompact(context)) return next;
    return Row(
      children: [
        next,
        const SizedBox(width: Spacing.sm),
        if (_index > 0)
          TextButton(
              onPressed: () => _go(_index - 1), child: const Text('Back')),
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  final int count;
  final int index;
  const _Dots({required this.count, required this.index});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: Motion.spatialFastTime,
            curve: Motion.spatialFast,
            margin: const EdgeInsets.only(right: Spacing.xs),
            width: i == index ? 28 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == index ? scheme.primary : scheme.outlineVariant,
              borderRadius: BorderRadius.circular(Radii.full),
            ),
          ),
      ],
    );
  }
}
