import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/theme/app_theme.dart';
import 'package:open_campus/shared/widgets.dart';

/// Widget tests for the design-system components: they render, respond to
/// taps, and the theme's contrast guarantees hold.
Widget _wrap(Widget child,
    {Size size = const Size(390, 844), ThemeData? theme}) {
  return MediaQuery(
    data: MediaQueryData(size: size),
    child: MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('AppTheme contrast', () {
    const seeds = [
      AppColors.seed,
      Color(0xFF05BADD),
      Color(0xFFE8A100),
      Color(0xFF7C3AED),
      Color(0xFF546A7B),
    ];
    for (final seed in seeds) {
      for (final (name, theme) in [
        ('light', AppTheme.light(seed: seed)),
        ('dark', AppTheme.dark(seed: seed)),
        ('black', AppTheme.dark(seed: seed, black: true)),
      ]) {
        test('text is readable in $name with $seed', () {
          final p = theme.extension<AppPalette>()!;
          final s = theme.colorScheme;
          void readable(Color text, Color on, String reason) =>
              expect(contrastRatio(text, on), greaterThanOrEqualTo(4.5),
                  reason: reason);

          for (final (name, c) in [
            for (final t in StatusTone.values) (t.name, p.tone(t)),
            for (final (i, c) in p.courses.indexed) ('course $i', c),
          ]) {
            readable(c.onContainer, c.container, '$name in a badge');
            readable(c.onCard, c.card, '$name on a card');
            readable(c.ink, s.surface, '$name as text');
          }
          readable(s.onPrimary, s.primary, 'button');
          readable(s.onSurface, p.canvas, 'page');
          readable(s.onSurfaceVariant, s.surfaceContainerHigh, 'quiet text');
          readable(s.onSecondaryContainer, s.secondaryContainer, 'selected');
          readable(s.onInverseSurface, s.inverseSurface, 'tab');
          readable(s.inversePrimary, s.inverseSurface, 'snack bar action');
        });
      }
    }

    test('nothing in the dark is filled with a dimmed warm colour', () {
      final t = AppTheme.dark();
      final p = t.extension<AppPalette>()!;
      double saturation(Color c) => HSLColor.fromColor(c).saturation;
      for (final c in [
        for (final tone in StatusTone.values) p.tone(tone).card,
        for (final c in p.courses) c.card,
        t.colorScheme.surface,
        t.colorScheme.secondaryContainer,
        p.canvas,
      ]) {
        expect(saturation(c), lessThan(0.06), reason: '$c looks brown');
      }
    });

    test('type scale uses Google Sans Flex with bold headlines', () {
      final t = AppTheme.light();
      expect(t.textTheme.bodyMedium?.fontFamily, 'Google Sans Flex');
      expect(t.textTheme.bodyMedium?.letterSpacing, 0);
      expect(t.textTheme.headlineMedium?.fontWeight, FontWeight.w600);
    });
  });

  group('States', () {
    testWidgets('ErrorState shows message and fires retry', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(_wrap(ErrorState(
        message: 'Network down',
        onRetry: () => tapped++,
      )));
      expect(find.text('Couldn’t load'), findsOneWidget);
      expect(find.text('Network down'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(tapped, 1);
    });

    testWidgets('EmptyState without action has no button', (tester) async {
      await tester.pumpWidget(_wrap(const EmptyState(title: 'Nothing here')));
      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets(
        'FreshnessLine hides when live and shows saved copy when cached',
        (tester) async {
      await tester.pumpWidget(_wrap(const FreshnessLine(live: true)));
      expect(find.byType(Icon), findsNothing);

      await tester.pumpWidget(_wrap(FreshnessLine(
        at: DateTime.now().subtract(const Duration(minutes: 5)),
        error: 'offline',
        onRetry: () {},
      )));
      expect(find.textContaining('Couldn’t refresh'), findsOneWidget);
      expect(find.textContaining('5 min ago'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('SegmentedControl', () {
    testWidgets('selects on tap and ignores disabled options', (tester) async {
      String? picked;
      await tester.pumpWidget(_wrap(SegmentedControl<String>(
        options: const [
          SegmentOption('a', 'All'),
          SegmentOption('b', 'Mine'),
          SegmentOption('c', 'Off', enabled: false),
        ],
        value: 'a',
        onChanged: (v) => picked = v,
      )));
      await tester.tap(find.text('Mine'));
      expect(picked, 'b');
      picked = null;
      await tester.tap(find.text('Off'));
      expect(picked, isNull);
    });
  });

  group('ListRow / RowGroup', () {
    testWidgets('renders title, subtitle, value and taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_wrap(RowGroup(
        title: 'Group',
        children: [
          ListRow(
            leading: const Icon(AppIcons.results),
            title: 'Results',
            subtitle: 'GPA and CGPA',
            value: '3.80',
            onTap: () => taps++,
          ),
          const ListRow(title: 'Static'),
        ],
      )));
      expect(find.text('Group'), findsOneWidget);
      expect(find.text('GPA and CGPA'), findsOneWidget);
      expect(find.text('3.80'), findsOneWidget);
      await tester.tap(find.text('Results'));
      expect(taps, 1);
      // Rows meet the 48-px touch minimum.
      final size = tester.getSize(find.byType(ListRow).first);
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });

  group('StatStrip', () {
    testWidgets('wraps to two columns on a phone with four items',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(const StatStrip(items: [
        StatBlock(label: 'A', value: '1'),
        StatBlock(label: 'B', value: '2'),
        StatBlock(label: 'C', value: '3'),
        StatBlock(label: 'D', value: '4'),
      ])));
      expect(find.text('D'), findsOneWidget);
      final a = tester.getTopLeft(find.text('A'));
      final c = tester.getTopLeft(find.text('C'));
      expect(c.dy, greaterThan(a.dy)); // C is on the second row
    });

    testWidgets('stays on one row on a wide screen', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(
        const StatStrip(items: [
          StatBlock(label: 'A', value: '1'),
          StatBlock(label: 'B', value: '2'),
          StatBlock(label: 'C', value: '3'),
          StatBlock(label: 'D', value: '4'),
        ]),
        size: const Size(1400, 900),
      ));
      final a = tester.getTopLeft(find.text('A'));
      final d = tester.getTopLeft(find.text('D'));
      expect(d.dy, a.dy);
    });
  });

  group('PageScaffold', () {
    testWidgets(
        'centres content on a desktop width and keeps gutters on phones',
        (tester) async {
      Future<double> leftOf(Size size) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(_wrap(
          const PageScaffold(
            title: 'T',
            body: SizedBox(key: Key('body'), height: 10),
          ),
          size: size,
        ));
        return tester.getTopLeft(find.byKey(const Key('body'))).dx;
      }

      addTearDown(tester.view.reset);
      final phone = await leftOf(const Size(390, 844));
      expect(phone, Spacing.lg);
      final desktop = await leftOf(const Size(1600, 900));
      expect(desktop, (1600 - Breakpoints.contentMaxWidth) / 2);
    });
  });
}
