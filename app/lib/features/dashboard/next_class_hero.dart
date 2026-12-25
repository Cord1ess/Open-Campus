import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../academics/class_routine_page.dart';
import '../academics/next_class.dart';
import 'dashboard_controller.dart';

/// Home's focal block: the next class, or the one in progress.
class NextClassHero extends ConsumerWidget {
  const NextClassHero({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider).dataOrNull;
    final term = home?.currentTerm;
    return Panel(
      hue: Hue.lavender,
      radius: Radii.xl,
      padding: EdgeInsets.zero,
      onTap: () => context.push(const ClassRoutinePage()),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 196),
        child: Stack(
          children: [
            const Positioned(right: -18, top: 18, child: _ShapeCluster()),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Spacing.xl, Spacing.xl, 128, Spacing.xl),
              child: NextClassInfo(
                routine: home?.routine ?? const [],
                emptyKicker:
                    home == null ? 'Getting your day ready' : 'This term',
                emptyTitle: home == null
                    ? 'Loading…'
                    : term?.name ?? term?.code ?? 'No classes scheduled',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShapeCluster extends StatelessWidget {
  const _ShapeCluster();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: SizedBox(
        width: 156,
        height: 156,
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              child: SizedBox.square(
                dimension: 104,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SpinningShape(
                      size: 104,
                      color: p.accent,
                      period: const Duration(seconds: 28),
                    ),
                    Icon(AppIcons.course, size: 40, color: p.onAccent),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 8,
              bottom: 8,
              child: SpinningShape(
                size: 64,
                color: p.container(Hue.sky),
                kind: ExpressiveShapeKind.clover,
                rotation: 0.4,
                period: const Duration(seconds: 18),
                reverse: true,
                bob: 3,
              ),
            ),
            Positioned(
              right: 30,
              bottom: 0,
              child: IdleSpin(
                period: const Duration(seconds: 6),
                bob: 4,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
