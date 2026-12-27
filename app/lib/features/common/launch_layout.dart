import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/brand_logo.dart';
import '../../shared/widgets.dart';

/// The frame of the screens before the app itself: a coloured stage that shows
/// what the app is about, connected to a card with what there is to read or do.
/// The card is below the stage on a phone, and beside it where it is wide.
class LaunchLayout extends StatefulWidget {
  /// Fills the stage. Told how much room there is; not built when that is too
  /// little to show anything, such as above an open keyboard. The stage is then
  /// a strip of colour.
  final Widget Function(BuildContext context, Size size) stage;
  final StatusTone tone;

  /// Turns the shapes behind the stage by one lobe each.
  final int step;

  /// At the end of the bar with the logo.
  final Widget action;

  /// Scrolls when it has to; [footer] stays in reach below it.
  final Widget body;
  final Widget? footer;

  const LaunchLayout({
    super.key,
    required this.stage,
    required this.action,
    required this.body,
    this.footer,
    this.tone = StatusTone.accent,
    this.step = 0,
  });

  /// Stage and card side by side. A phone on its side has room for that too.
  static bool isWide(BuildContext context) =>
      _isWide(MediaQuery.sizeOf(context));

  static bool _isWide(Size s) =>
      s.width >= Breakpoints.expanded || s.width >= 560 && s.width > s.height;

  @override
  State<LaunchLayout> createState() => _LaunchLayoutState();
}

class _LaunchLayoutState extends State<LaunchLayout> {
  /// Turning the phone moves the card without losing what is typed or focused.
  final _card = GlobalKey();

  static const _minShapesHeight = 56.0;
  static const _minPictureHeight = 100.0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = LaunchLayout._isWide(size);
    final roomy = size.width >= Breakpoints.expanded && size.height >= 600;
    final margin = roomy ? Spacing.lg : Spacing.sm;

    final bar = Row(
      children: [
        BrandLogo(height: roomy ? 48 : 40),
        const Spacer(),
        widget.action,
      ],
    );
    final content = KeyedSubtree(
      key: _card,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: SingleChildScrollView(child: widget.body)),
          if (widget.footer != null) ...[
            const SizedBox(height: Spacing.xl),
            widget.footer!,
          ],
        ],
      ),
    );

    return Scaffold(
      backgroundColor: context.palette.canvas,
      body: SafeArea(
        minimum: EdgeInsets.all(margin),
        child: wide
            ? _sideBySide(size, bar, content, roomy: roomy)
            : _stacked(bar, content),
      ),
    );
  }

  Widget _stacked(Widget bar, Widget content) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Spacing.md, Spacing.xs, Spacing.xs, Spacing.sm),
            child: bar,
          ),
          Expanded(
            child: _group(LayoutBuilder(
              builder: (context, c) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // What the card leaves, which is nothing if it has to scroll.
                  Expanded(
                    child: _stage(const EdgeInsets.only(bottom: groupGap)),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: c.maxHeight),
                    child: _surface(
                      padding: EdgeInsets.all(c.maxWidth < Breakpoints.medium
                          ? Spacing.xl - 4
                          : Spacing.xxl),
                      child: content,
                    ),
                  ),
                ],
              ),
            )),
          ),
        ],
      );

  Widget _sideBySide(Size size, Widget bar, Widget content,
          {required bool roomy}) =>
      _group(Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _stage(const EdgeInsets.only(right: groupGap))),
          SizedBox(
            width: math.min(size.width * 0.44, 600),
            child: _surface(
              padding: roomy
                  ? const EdgeInsets.all(Spacing.xl)
                  : const EdgeInsets.fromLTRB(
                      Spacing.lg, Spacing.xs, Spacing.sm, Spacing.md),
              child: Column(
                children: [
                  bar,
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(
                            top: Spacing.sm, right: roomy ? 0 : Spacing.sm),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: content,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ));

  /// The stage and the card as one connected group: wide corners outside,
  /// tight ones where they meet.
  Widget _group(Widget child) =>
      ClipRRect(borderRadius: BorderRadius.circular(Radii.xl), child: child);

  static final _inner = BorderRadius.circular(Radii.xs);

  Widget _surface({required EdgeInsets padding, required Widget child}) =>
      Material(
        color: context.scheme.surface,
        borderRadius: _inner,
        child: Padding(padding: padding, child: child),
      );

  Widget _stage(EdgeInsets gap) => LayoutBuilder(builder: (context, c) {
        if (c.maxHeight <= gap.vertical) return const SizedBox();
        final size = gap.deflateSize(c.biggest);
        return Padding(
          padding: gap,
          child: AnimatedContainer(
            duration: Motion.effectsTime,
            curve: Motion.effects,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: context.palette.tone(widget.tone).card,
                borderRadius: _inner),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (size.height >= _minShapesHeight)
                  _Shapes(size, tone: widget.tone, step: widget.step),
                if (size.height >= _minPictureHeight)
                  widget.stage(context, size),
              ],
            ),
          ),
        );
      });
}

/// Cookies half in the picture, turning a little with every step.
class _Shapes extends StatelessWidget {
  final Size size;
  final StatusTone tone;
  final int step;
  const _Shapes(this.size, {required this.tone, required this.step});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final dark = scheme.brightness == Brightness.dark;
    final blue =
        dark ? context.palette.tone(StatusTone.info).container : AppColors.blue;
    final accent = tone == StatusTone.accent;
    // The words of the blue stage reach into the corners of a low one.
    final corners = accent || size.height >= 200;
    final unit = math.max(size.shortestSide, 160.0);

    Widget cookie(double diameter, Offset center, Color color, int direction) =>
        Positioned(
          left: center.dx * size.width - diameter / 2,
          top: center.dy * size.height - diameter / 2,
          width: diameter,
          height: diameter,
          child: AnimatedRotation(
            turns: direction * step / 9,
            duration: Motion.spatialTime,
            curve: Motion.spatial,
            child: DecoratedBox(
              decoration:
                  ShapeDecoration(color: color, shape: const CookieBorder()),
            ),
          ),
        );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Lighter than the stage: darker, orange and grey both turn brown.
        cookie(unit * 1.25, const Offset(0.9, 0.1),
            Colors.white.withValues(alpha: dark ? 0.04 : 0.3), 1),
        if (corners) ...[
          cookie(unit * 0.4, const Offset(0.05, 0.94),
              accent ? scheme.primary : blue, -1),
          cookie(unit * 0.26, const Offset(0.96, 0.9),
              accent ? blue : scheme.primary, 1),
        ],
      ],
    );
  }
}
