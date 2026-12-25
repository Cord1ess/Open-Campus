import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import 'app_icons.dart';
import 'now.dart';

/// A dark pill counting down to [target], second by second. It only runs while
/// it can be seen: not in the background, on a covered page or in another tab.
class CountdownPill extends ConsumerStatefulWidget {
  /// What happens at [target], e.g. "Starts in".
  final String label;
  final DateTime target;
  const CountdownPill({super.key, required this.label, required this.target});

  @override
  ConsumerState<CountdownPill> createState() => _CountdownPillState();
}

class _CountdownPillState extends ConsumerState<CountdownPill> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: _stop,
      onShow: () => _visible ? setState(_start) : null,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _visible ? _start() : _stop();
  }

  void _start() {
    _timer?.cancel();
    _timer =
        Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  /// "01:02:03", or "2d 01:02:03" when a day or more away.
  static String _format(Duration d) {
    if (d.isNegative) d = Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    final clock = '${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:'
        '${two(d.inSeconds % 60)}';
    return d.inDays > 0 ? '${d.inDays}d $clock' : clock;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final left = widget.target.difference(ref.watch(clockProvider)());
    return RepaintBoundary(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: Spacing.md, vertical: 6),
          decoration: BoxDecoration(
            color: p.ink,
            borderRadius: BorderRadius.circular(Radii.full),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.time, size: 16, color: p.onInk),
              const SizedBox(width: 6),
              Text('${widget.label} ',
                  style: context.text.labelMedium?.copyWith(color: p.onInk)),
              Text(_format(left),
                  style: context.text.labelLarge?.copyWith(
                      color: p.onInk,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabularFigures)),
            ],
          ),
        ),
      ),
    );
  }
}
