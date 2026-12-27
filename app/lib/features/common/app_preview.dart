import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';

/// A picture of the app, drawn from its own parts at [width] and scaled to the
/// room there is. Nobody can press or tab into it, and a screen reader hears
/// only [label].
class AppPreview extends StatelessWidget {
  final String label;
  final double width;
  final double maxScale;
  final AlignmentGeometry alignment;

  /// Shows figures and names nobody has, and says so below them.
  final bool madeUp;
  final Widget child;
  const AppPreview({
    super.key,
    required this.label,
    required this.width,
    required this.child,
    this.maxScale = 1.6,
    this.alignment = Alignment.center,
    this.madeUp = true,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        image: true,
        child: ExcludeSemantics(
          child: ExcludeFocus(
            child: IgnorePointer(
              child: MediaQuery.withNoTextScaling(
                child: Align(
                  alignment: alignment,
                  child: SizedBox(
                    width: width * maxScale,
                    height: double.infinity,
                    child: FittedBox(
                      alignment: alignment,
                      child: SizedBox(
                        width: width,
                        child: madeUp
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  child,
                                  const SizedBox(height: Spacing.sm),
                                  Text('Example data',
                                      textAlign: TextAlign.center,
                                      style: context.text.labelMedium?.copyWith(
                                          color:
                                              context.scheme.onSurfaceVariant)),
                                ],
                              )
                            : child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Home on an ordinary day, with as much of it as [size] can show.
class DayPreview extends StatelessWidget {
  final Size size;

  /// With the week below it, where there is room.
  final bool week;
  const DayPreview(this.size, {super.key, this.week = false});

  static const _label = 'Example of the home page, with made-up data.';

  @override
  Widget build(BuildContext context) {
    final large = size.width >= 520;
    // Not so small that nobody can read it.
    final fitsWeek =
        week && size.height >= 540 && size.height > size.width * 0.68;
    if (large && (week || size.height < size.width * 0.9)) {
      return AppPreview(
        label: _label,
        width: 672,
        alignment: week ? Alignment.centerLeft : Alignment.center,
        child: Stacked(gap: Spacing.lg, children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stacked(gap: Spacing.lg, children: [
                  Reveal(child: _ClassNow()),
                  Reveal(index: 2, child: _Figures()),
                ]),
              ),
              SizedBox(width: Spacing.lg),
              Expanded(child: Reveal(index: 1, child: _Today())),
            ],
          ),
          if (fitsWeek)
            const Reveal(index: 3, child: _Week(days: 5, hourHeight: 46)),
        ]),
      );
    }
    return AppPreview(
      label: _label,
      width: large ? 380 : 328,
      child: Stacked(gap: Spacing.md, children: [
        const Reveal(child: _ClassNow()),
        if (size.height >= 250)
          Reveal(index: 1, child: _Today(rows: large ? 4 : 2)),
        if (size.height >= 380) const Reveal(index: 2, child: _Figures()),
      ]),
    );
  }
}

class _ClassNow extends StatelessWidget {
  const _ClassNow();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.palette.tone(StatusTone.accent);
    return Panel(
      colors: colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text('In class now',
                      style: text.labelLarge?.copyWith(color: colors.onCard))),
              Text('Ends in 30 min',
                  style: text.labelLarge?.copyWith(color: colors.onCard)),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Text('Data Structures',
              style: text.headlineSmall?.copyWith(color: colors.onCard)),
          Text('Section A · Room 100',
              style: text.bodySmall?.copyWith(color: colors.onCard)),
          const SizedBox(height: Spacing.md),
          WavyProgress(
            label: '',
            value: 0.62,
            trackColor: colors.onCard.withValues(alpha: 0.16),
          ),
        ],
      ),
    );
  }
}

class _Today extends StatelessWidget {
  final int rows;
  const _Today({this.rows = 4});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget tile(String text, ToneColors colors) => Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: colors.container,
              borderRadius: BorderRadius.circular(Radii.md)),
          child: Text(text,
              style:
                  context.text.labelLarge?.copyWith(color: colors.onContainer)),
        );
    return RowGroup(
      children: [
        ListRow(
          leading: tile('PHY', p.courses[0]),
          title: 'Physics',
          subtitle: 'Section B · Room 200',
          value: '11:11 AM',
        ),
        ListRow(
          leading: tile('ENG', p.courses[1]),
          title: 'English',
          subtitle: 'Section C · Room 300',
          value: '2:00 PM',
        ),
        ListRow(
          leading: tile('৳', p.tone(StatusTone.accent)),
          title: 'Pay at least ৳ 10,000',
          subtitle: 'In 5 days',
        ),
        ListRow(
          leading: tile('A', p.courses[2]),
          title: 'Data Structures',
          subtitle: '40 of 50 marks so far',
        ),
      ].take(rows).toList(),
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures();

  @override
  Widget build(BuildContext context) => const StatStrip(items: [
        StatBlock(label: 'CGPA', value: '3.50'),
        StatBlock(label: 'Attendance', value: '90%'),
        StatBlock(label: 'Credits', value: '60'),
      ]);
}

/// A week of classes with a teacher's counselling hours between them.
class WeekPreview extends StatelessWidget {
  final Size size;
  const WeekPreview(this.size, {super.key});

  @override
  Widget build(BuildContext context) {
    final wide = size.width >= 520;
    final square = size.height > size.width * 0.75;
    return AppPreview(
      label: 'Example of a week with made-up data: classes on a calendar, and '
          'a teacher’s counselling hours between them.',
      width: wide ? 672 : 420,
      child: Reveal(
        child: _Week(
          days: wide ? 5 : 3,
          hourHeight: wide ? (square ? 72 : 52) : (square ? 64 : 44),
        ),
      ),
    );
  }
}

class _Week extends StatelessWidget {
  final int days;
  final double hourHeight;
  const _Week({required this.days, required this.hourHeight});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    WeekEvent event(
            int day, int start, String title, ToneColors colors, String room) =>
        WeekEvent(
          id: '$day $start',
          day: day,
          start: start,
          end: start + 80,
          title: title,
          details: ['Room $room'],
          colors: colors,
        );
    // As on the other pictures.
    final [physics, english, data, ...] = p.courses;
    final teacher = p.tone(StatusTone.info);
    return Material(
      // The page a calendar is on in the app.
      color: p.canvas,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, Spacing.md, Spacing.md, 0),
        child: WeekCalendar(
          // Any Sunday: a date here would only grow old.
          now: DateTime(2000, 1, 2, 9, 30),
          hourHeight: hourHeight,
          minDays: days,
          events: [
            event(0, 9 * 60, 'Data Structures', data, '100'),
            event(0, 11 * 60 + 11, 'Counselling', teacher, '400'),
            event(1, 9 * 60, 'Data Structures', data, '100'),
            event(1, 11 * 60 + 11, 'Physics', physics, '200'),
            event(2, 10 * 60 + 30, 'Counselling', teacher, '400'),
            event(2, 12 * 60 + 31, 'English', english, '300'),
            if (days > 3) ...[
              event(3, 9 * 60, 'Physics', physics, '200'),
              event(4, 11 * 60 + 11, 'English', english, '300'),
            ],
          ],
        ),
      ),
    );
  }
}

/// The way the data takes: UCAM, the server, the student. From left to right, or
/// down where the stage is higher than wide.
class PathPreview extends StatelessWidget {
  final Size size;
  const PathPreview(this.size, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final text = context.text;
    final ink = scheme.onSurface;
    final dark = scheme.brightness == Brightness.dark;
    final down = size.height > size.width * 0.9;
    final stops = [
      (
        AppIcons.courses,
        scheme.tertiary,
        scheme.onTertiary,
        'UCAM',
        'Your own account'
      ),
      (
        AppIcons.server,
        dark ? scheme.inverseSurface : scheme.tertiaryContainer,
        dark ? scheme.onInverseSurface : scheme.onTertiaryContainer,
        'Our server',
        'Keeps none of it'
      ),
      (
        AppIcons.device,
        scheme.primary,
        scheme.onPrimary,
        'You',
        'See it all clearly'
      ),
    ];

    Widget stop(int i) {
      final (icon, fill, onFill, name, what) = stops[i];
      final shape = Container(
        width: 96,
        height: 96,
        decoration: ShapeDecoration(color: fill, shape: const CookieBorder()),
        child: Icon(icon, size: 42, color: onFill),
      );
      final align = down ? TextAlign.start : TextAlign.center;
      final words = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            down ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Text(name,
              textAlign: align, style: text.titleLarge?.copyWith(color: ink)),
          Text(what,
              textAlign: align, style: text.bodyMedium?.copyWith(color: ink)),
        ],
      );
      return Reveal(
        index: i * 2,
        child: down
            ? Row(children: [
                shape,
                const SizedBox(width: Spacing.lg),
                Expanded(child: words),
              ])
            : SizedBox(
                width: 128,
                child: Column(children: [
                  shape,
                  const SizedBox(height: Spacing.sm),
                  words,
                ]),
              ),
      );
    }

    final wave = CustomPaint(
        size: const Size(36, 12), painter: _LinkPainter(scheme.primary));
    final link = down
        ? Container(
            width: 96,
            height: 40,
            alignment: Alignment.center,
            child: RotatedBox(quarterTurns: 1, child: wave),
          )
        : Padding(padding: const EdgeInsets.only(top: 42), child: wave);
    final path = [stop(0), link, stop(1), link, stop(2)];
    return AppPreview(
      label: 'UCAM has your account, our server passes your data on and keeps '
          'none of it, and your device shows it.',
      width: down ? 240 : 456,
      madeUp: false,
      child: down
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: path)
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: path),
    );
  }
}

/// The wave of the app's progress bars, as a line from one stop to the next.
class _LinkPainter extends CustomPainter {
  final Color color;
  const _LinkPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2, w = size.width;
    canvas.drawPath(
      Path()
        ..moveTo(2, y)
        ..cubicTo(w * 0.2, y - 6, w * 0.3, y - 6, w / 2, y)
        ..cubicTo(w * 0.7, y + 6, w * 0.8, y + 6, w - 2, y),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LinkPainter old) => old.color != color;
}
