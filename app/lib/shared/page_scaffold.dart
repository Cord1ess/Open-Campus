import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import 'app_icons.dart';
import 'responsive.dart';
import 'states.dart';

/// The frame of every page: a title bar, and below it one scrolling column, or
/// two that scroll on their own when there is a [side].
class PageScaffold extends StatelessWidget {
  final String title;
  final List<Widget> actions;

  /// The views of this page. Beside the title when there is room, else above
  /// the content.
  final Widget? tabs;
  final Future<void> Function()? onRefresh;
  final Widget body;

  /// A second column of [sideWidth]. Pass it only where two fit
  /// ([Breakpoints.isExpanded]).
  final Widget? side;
  final double sideWidth;

  /// Puts [side] before [body], as the list of a list-detail page.
  final bool sideFirst;
  final double maxWidth;
  final ScrollController? controller;

  const PageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.tabs,
    this.onRefresh,
    this.side,
    this.sideWidth = 360,
    this.sideFirst = false,
    this.maxWidth = Breakpoints.contentMaxWidth,
    this.controller,
  });

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, c) => _build(context, c.maxWidth));

  Widget _build(BuildContext context, double width) {
    final gutter = Breakpoints.gutter(context);
    final margin =
        width > maxWidth + gutter * 2 ? (width - maxWidth) / 2 : gutter;
    final tabsBelow = tabs != null && !Breakpoints.isExpanded(context);
    final inner = ModalRoute.of(context)?.canPop ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget column(Widget child,
        {double left = 0, double right = 0, bool main = true}) {
      final scroll = SingleChildScrollView(
        controller: main ? controller : null,
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(left, Spacing.sm, right,
            Spacing.xxl + MediaQuery.paddingOf(context).bottom),
        child: child,
      );
      if (!main || onRefresh == null) return scroll;
      return RefreshIndicator(onRefresh: onRefresh!, child: scroll);
    }

    final Widget content;
    if (side case final side?) {
      final first = sideFirst;
      final sideColumn = SizedBox(
        width: sideWidth + margin,
        child: column(side,
            left: first ? margin : 0, right: first ? 0 : margin, main: false),
      );
      final mainColumn = Expanded(
        child:
            column(body, left: first ? 0 : margin, right: first ? margin : 0),
      );
      const gap = SizedBox(width: Spacing.xl);
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: first
            ? [sideColumn, gap, mainColumn]
            : [mainColumn, gap, sideColumn],
      );
    } else {
      content = column(
        tabsBelow ? Stacked(gap: Spacing.lg, children: [tabs!, body]) : body,
        left: margin,
        right: margin,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appBarOverlayStyle(isDark),
      child: Scaffold(
        backgroundColor: context.palette.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 64,
                child: Padding(
                  // An icon button's glyph, not its target, lines up with the
                  // content below.
                  padding: EdgeInsets.only(
                    left: inner ? margin - Spacing.sm : margin,
                    right: margin - Spacing.sm,
                  ),
                  child: Row(
                    children: [
                      if (inner) ...[
                        IconButton(
                          icon: const Icon(AppIcons.back),
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: Spacing.xs),
                      ],
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: inner
                                  ? context.text.titleLarge
                                  : context.text.headlineMedium),
                        ),
                      ),
                      if (tabs != null && !tabsBelow) ...[
                        const SizedBox(width: Spacing.lg),
                        SizedBox(width: 400, child: tabs),
                        const SizedBox(width: Spacing.md),
                      ],
                      // A mouse can't pull the page down.
                      if (onRefresh != null && !Breakpoints.isCompact(context))
                        _RefreshButton(onRefresh!),
                      ...actions,
                    ],
                  ),
                ),
              ),
              if (tabsBelow && side != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(margin, 0, margin, Spacing.sm),
                  child: tabs,
                ),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }
}

class _RefreshButton extends StatefulWidget {
  final Future<void> Function() onRefresh;
  const _RefreshButton(this.onRefresh);

  @override
  State<_RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<_RefreshButton> {
  bool _busy = false;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } catch (_) {/* the page shows it */} finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Refresh',
        onPressed: _busy ? null : _refresh,
        icon: _busy
            ? const ExpressiveLoader(size: 24)
            : const Icon(AppIcons.refresh),
      );
}
