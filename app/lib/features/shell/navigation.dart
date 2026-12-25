import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';
import '../../shared/app_icons.dart';
import '../../shared/avatar.dart';
import '../../shared/brand_logo.dart';
import '../dashboard/dashboard_controller.dart';
import '../profile/profile_page.dart';
import 'shell_state.dart';

extension on ShellTab {
  (String, IconData, IconData) get _look => switch (this) {
        ShellTab.home => ('Home', AppIcons.home, AppIcons.homeSelected),
        ShellTab.schedule => (
            'Schedule',
            AppIcons.schedule,
            AppIcons.scheduleSelected
          ),
        ShellTab.courses => (
            'Courses',
            AppIcons.courses,
            AppIcons.coursesSelected
          ),
        ShellTab.finance => (
            'Finance',
            AppIcons.finance,
            AppIcons.financeSelected
          ),
        ShellTab.plan => ('Plan', AppIcons.plan, AppIcons.planSelected),
      };
}

/// The navigation bar of a phone.
class NavBar extends StatelessWidget {
  final ShellTab tab;
  final ValueChanged<ShellTab> onSelect;
  const NavBar({super.key, required this.tab, required this.onSelect});

  @override
  Widget build(BuildContext context) => Material(
        color: context.scheme.surface,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                for (final t in ShellTab.values)
                  Expanded(
                    child: _Destination(
                      tab: t,
                      selected: t == tab,
                      onTap: () => onSelect(t),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

double railWidth(bool expanded) => expanded ? 236 : 92;

/// The navigation beside the page: names under the icons, or next to them when
/// [expanded].
class NavRail extends StatelessWidget {
  final ShellTab tab;
  final ValueChanged<ShellTab> onSelect;
  final bool expanded;

  /// Null when there is no room to choose.
  final VoidCallback? onToggle;
  const NavRail({
    super.key,
    required this.tab,
    required this.onSelect,
    required this.expanded,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final width = railWidth(expanded);
    final toggle = onToggle == null
        ? null
        : IconButton(
            icon: Icon(expanded ? AppIcons.menuOpen : AppIcons.menu),
            tooltip: expanded ? 'Fold the menu' : 'Unfold the menu',
            onPressed: onToggle,
          );
    return AnimatedContainer(
      duration: reduceMotion(context) ? Duration.zero : Motion.spatialFastTime,
      curve: Motion.settle,
      width: width,
      color: context.scheme.surface,
      child: ClipRect(
        // Laid out at its final width, and uncovered by the animation.
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: width,
          maxWidth: width,
          child: SafeArea(
            right: false,
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: expanded ? Spacing.md : Spacing.sm,
                  vertical: Spacing.md),
              child: Column(
                crossAxisAlignment: expanded
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                children: [
                  if (expanded)
                    Row(
                      children: [
                        const SizedBox(width: Spacing.md),
                        const BrandLogo(height: 36),
                        const Spacer(),
                        if (toggle != null) toggle,
                      ],
                    )
                  else ...[
                    if (toggle != null) toggle,
                    const SizedBox(height: Spacing.sm),
                    const BrandIcon(size: 34),
                  ],
                  const SizedBox(height: Spacing.xl),
                  Expanded(
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final t in ShellTab.values)
                            Padding(
                              padding: EdgeInsets.only(
                                  bottom: expanded ? Spacing.xs : Spacing.sm),
                              child: _Destination(
                                tab: t,
                                selected: t == tab,
                                expanded: expanded,
                                onTap: () => onSelect(t),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  _Account(expanded: expanded),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatefulWidget {
  final ShellTab tab;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;
  const _Destination({
    required this.tab,
    required this.selected,
    required this.onTap,
    this.expanded = false,
  });

  @override
  State<_Destination> createState() => _DestinationState();
}

class _DestinationState extends State<_Destination> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final (label, icon, selectedIcon) = widget.tab._look;
    final selected = widget.selected;
    // In the dark a bright pill this large would outshine the page.
    final (pillColor, onPill) = scheme.brightness == Brightness.dark
        ? (scheme.secondaryContainer, scheme.primary)
        : (scheme.primaryContainer, scheme.onPrimaryContainer);
    final glyph = AnimatedSwitcher(
      duration: Motion.effectsFastTime,
      child: Icon(
        selected ? selectedIcon : icon,
        key: ValueKey(selected),
        size: 24,
        color: selected ? onPill : scheme.onSurfaceVariant,
      ),
    );
    final name = Text(
      label,
      maxLines: 1,
      softWrap: false,
      style:
          (widget.expanded ? context.text.labelLarge : context.text.labelMedium)
              ?.copyWith(
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : null),
    );

    // The pill grows out of the icon.
    Widget pill({double? width, required double height, Widget? child}) =>
        TweenAnimationBuilder<double>(
          tween: Tween(end: selected ? 1 : 0),
          duration:
              reduceMotion(context) ? Duration.zero : Motion.spatialFastTime,
          curve: selected ? Motion.spatialFast : Motion.effects,
          builder: (context, t, child) => SizedBox(
            width: width,
            height: height,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (_hover && !selected)
                  _shape(scheme.onSurface.withValues(alpha: 0.06), 1),
                if (t > 0)
                  _shape(pillColor.withValues(alpha: t.clamp(0, 1)),
                      0.6 + 0.4 * t),
                child!,
              ],
            ),
          ),
          child: child,
        );

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: InkResponse(
        onTap: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(Radii.xl),
        child: widget.expanded
            ? pill(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                  child: Row(children: [
                    glyph,
                    const SizedBox(width: Spacing.md),
                    Expanded(child: name),
                  ]),
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    pill(width: 56, height: 32, child: glyph),
                    const SizedBox(height: Spacing.xs),
                    SizedBox(
                      height: 18,
                      child: FittedBox(fit: BoxFit.scaleDown, child: name),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  static Widget _shape(Color color, double widthFactor) => Positioned.fill(
        child: FractionallySizedBox(
          widthFactor: widthFactor.clamp(0, 1),
          child: DecoratedBox(
            decoration:
                ShapeDecoration(color: color, shape: const StadiumBorder()),
          ),
        ),
      );
}

/// Who is signed in, at the foot of the rail; it opens Profile.
class _Account extends ConsumerWidget {
  final bool expanded;
  const _Account({required this.expanded});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(homeProvider.select((s) => s.dataOrNull?.name));
    final avatar = Avatar(bytes: ref.watch(avatarProvider).value, radius: 20);
    void open() => ref.read(shellProvider.notifier).push(const ProfilePage());
    if (!expanded) {
      return IconButton(tooltip: 'Profile', onPressed: open, icon: avatar);
    }
    return Semantics(
      button: true,
      label: 'Profile and settings',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(Radii.lg),
        child: Padding(
          padding: const EdgeInsets.all(Spacing.sm),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name ?? 'Student',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelLarge),
                    Text('Profile and settings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
