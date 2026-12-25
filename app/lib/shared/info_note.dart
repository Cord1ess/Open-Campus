import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_icons.dart';

/// Something the reader should know, with an optional [action].
class InfoNote extends StatelessWidget {
  final String text;
  final String? title;
  final IconData icon;
  final StatusTone tone;
  final Widget? action;
  const InfoNote({
    super.key,
    required this.text,
    this.title,
    this.icon = AppIcons.info,
    this.tone = StatusTone.neutral,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.tone(tone);
    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.ink),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null)
                  Text(title!,
                      style: context.text.titleSmall
                          ?.copyWith(color: colors.onCard)),
                Text(text,
                    style: context.text.bodyMedium
                        ?.copyWith(color: colors.onCard)),
                if (action != null) ...[
                  const SizedBox(height: Spacing.md),
                  action!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
