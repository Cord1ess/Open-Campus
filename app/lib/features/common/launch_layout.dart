import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/brand_logo.dart';
import '../../shared/widgets.dart';

/// The frame of the screens before the app itself: a picture of what the app is
/// about, on the plain page as in the app, and a card with what there is to read
/// or do. The card is below the picture on a phone, and beside it where it is wide.
class LaunchLayout extends StatefulWidget {
  /// The picture. Told how much room there is; not built when that is too little
  /// to show anything, such as above an open keyboard.
  final Widget Function(BuildContext context, Size size) stage;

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
            child: LayoutBuilder(
              builder: (context, c) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // What the card leaves, which is nothing if it has to scroll.
                  Expanded(child: _stage()),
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
            ),
          ),
        ],
      );

  Widget _sideBySide(Size size, Widget bar, Widget content,
          {required bool roomy}) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _stage()),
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
      );

  Widget _surface({required EdgeInsets padding, required Widget child}) =>
      Material(
        color: context.scheme.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );

  Widget _stage() => LayoutBuilder(
      builder: (context, c) => c.maxHeight < _minPictureHeight
          ? const SizedBox()
          : widget.stage(context, c.biggest));
}
