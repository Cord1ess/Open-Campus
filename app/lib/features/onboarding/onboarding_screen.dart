import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';

/// First-run walkthrough: a centred card with three pages (How it works, Data
/// privacy, Features), each with a simple illustration. Follows the
/// user's theme.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  static const _count = 3;

  void _next() {
    if (_index < _count - 1) {
      _controller.nextPage(duration: Motion.spatialTime, curve: Motion.settle);
    } else {
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The pages, as tall as the longest one needs at the current text size.
  Widget _pages() {
    final cards = [
      const _Card(
        illustration: _HowItWorksArt(),
        title: 'How it works',
        body: 'Open Campus is a cleaner window into your UCAM portal. You sign '
            'in with your own account; it fetches your results, attendance, '
            'routine and dues live and shows them clearly organised.',
      ),
      const _Card(
        illustration: _PrivacyArt(),
        title: 'Your data stays yours',
        body: 'Everything is fetched live from your own account, and our '
            'servers keep none of it. Your password is never saved.',
      ),
      const _Card(
        illustration: _FeaturesArt(),
        title: 'Everything in one place',
        body: 'See your week and your teachers’ counselling hours on one '
            'calendar, follow your marks, and plan the next trimester.',
      ),
    ];
    return Stack(
      children: [
        const SizedBox(height: 340),
        for (final c in cards)
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: _Card(title: c.title, body: c.body),
          ),
        Positioned.fill(
          child: PageView(
            controller: _controller,
            onPageChanged: (i) => setState(() => _index = i),
            children: cards,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _count - 1;
    return Scaffold(
      backgroundColor: context.palette.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Spacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Reveal(
                child: Panel(
                  padding: const EdgeInsets.all(Spacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text('${_index + 1} of $_count',
                              style: context.text.labelMedium?.copyWith(
                                  color: context.scheme.onSurfaceVariant)),
                          const Spacer(),
                          if (!last)
                            TextButton(
                                onPressed: widget.onDone,
                                child: const Text('Skip')),
                        ],
                      ),
                      _pages(),
                      const SizedBox(height: Spacing.lg),
                      _Dots(count: _count, index: _index),
                      const SizedBox(height: Spacing.xl),
                      FilledButton(
                        onPressed: _next,
                        child: Text(last ? 'Get started' : 'Next'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A single onboarding page: illustration, title, body.
class _Card extends StatelessWidget {
  final Widget? illustration;
  final String title;
  final String body;
  const _Card({
    this.illustration,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
      child: Column(
        children: [
          SizedBox(height: 150, child: Center(child: illustration)),
          const SizedBox(height: Spacing.xl),
          Text(title,
              textAlign: TextAlign.center, style: context.text.titleLarge),
          const SizedBox(height: Spacing.sm),
          Text(body,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium
                  ?.copyWith(color: context.scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Phone, server, UCAM: the way the data takes.
class _HowItWorksArt extends StatelessWidget {
  const _HowItWorksArt();

  @override
  Widget build(BuildContext context) {
    final line =
        Container(width: 28, height: 3, color: context.scheme.outlineVariant);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ShapeIcon(AppIcons.device, size: 72),
          line,
          const ShapeIcon(AppIcons.server, tone: StatusTone.neutral, size: 72),
          line,
          const ShapeIcon(AppIcons.courses, tone: StatusTone.info, size: 72),
        ],
      ),
    );
  }
}

class _PrivacyArt extends StatelessWidget {
  const _PrivacyArt();

  @override
  Widget build(BuildContext context) =>
      const ShapeIcon(AppIcons.privacy, size: 128);
}

/// A few days of a week with classes, and one with a teacher.
class _FeaturesArt extends StatelessWidget {
  const _FeaturesArt();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final teacher = p.tone(StatusTone.info);
    // Column: blocks as (top, height, colour).
    final days = [
      [
        (0.0, 44.0, p.courses[0].container),
        (72.0, 44.0, p.courses[1].container)
      ],
      [(28.0, 60.0, p.courses[2].container)],
      [(0.0, 44.0, p.courses[0].container), (56.0, 34.0, teacher.container)],
      [(40.0, 44.0, p.courses[1].container)],
    ];
    return SizedBox(
      width: 232,
      height: 124,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, day) in days.indexed) ...[
            if (i > 0) const SizedBox(width: Spacing.xs),
            Expanded(
              child: Reveal(
                index: i,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.canvas,
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Stack(
                    children: [
                      for (final (top, height, color) in day)
                        Positioned(
                          left: 3,
                          right: 3,
                          top: top + 4,
                          height: height,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(Radii.sm),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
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
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: Motion.spatialFastTime,
            curve: Motion.spatialFast,
            margin: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            width: i == index ? 22 : 8,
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
