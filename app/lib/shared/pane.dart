import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'responsive.dart';

/// Shows [child] over the page, for a choice that belongs to it: a sheet on a
/// phone, a dialog where there is room.
Future<T?> showPane<T>(BuildContext context, Widget child) =>
    Breakpoints.isCompact(context)
        ? showModalBottomSheet<T>(
            context: context,
            useRootNavigator: true,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (context) => Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: FractionallySizedBox(heightFactor: 0.88, child: child),
            ),
          )
        : showDialog<T>(
            context: context,
            builder: (_) => Dialog(
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: 520, maxHeight: 680),
                child: Padding(
                    padding: const EdgeInsets.only(top: Spacing.xl),
                    child: child),
              ),
            ),
          );

/// The content of [showPane]: a title, something fixed below it such as a search
/// field, a scrolling [body] and the button that ends it.
class PaneLayout extends StatelessWidget {
  final String title;
  final Widget? header;
  final Widget body;
  final String action;
  final VoidCallback onAction;
  const PaneLayout({
    super.key,
    required this.title,
    this.header,
    required this.body,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
            child: Text(title, style: context.text.titleLarge),
          ),
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.xl, Spacing.lg, Spacing.xl, 0),
              child: header,
            ),
          const SizedBox(height: Spacing.md),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: body,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Spacing.lg),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: onAction, child: Text(action)),
            ),
          ),
        ],
      );
}
