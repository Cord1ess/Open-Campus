import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

/// Shows every screen with fixture data at phone, tablet and desktop sizes and
/// asserts that nothing overflows or throws. The sizes are tall so that the
/// whole page is painted: overflow is only reported for what is.
const _sizes = <String, Size>{
  'small phone': Size(320, 5000),
  'phone': Size(390, 5000),
  'tablet': Size(800, 4000),
  'desktop': Size(1440, 3000),
};

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: name, value: page) in pages.entries) {
    for (final MapEntry(key: sizeName, value: size) in _sizes.entries) {
      testWidgets('$name lays out on a $sizeName', (tester) async {
        for (final scale in [1.0, 1.3]) {
          await pumpPage(tester, page(), size: size, textScale: scale);
          expect(tester.takeException(), isNull, reason: 'text scale $scale');
        }
      });
    }
    testWidgets('$name lays out in the dark theme', (tester) async {
      await pumpPage(tester, page(), size: _sizes['phone']!, dark: true);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('every onboarding page fits', (tester) async {
    for (final scale in [1.0, 1.3]) {
      await pumpPage(tester, pages['onboarding']!(),
          size: const Size(320, 5000), textScale: scale);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Next'));
        await settle(tester, 12);
      }
      expect(find.text('Get started'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'text scale $scale');
    }
  });

  for (final (name, size) in [
    ('small phone', const Size(320, 640)),
    ('phone', const Size(390, 844)),
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('the shell switches tabs on a $name', (tester) async {
      for (final scale in [1.0, 1.3]) {
        await pumpPage(tester, const AppShell(), size: size, textScale: scale);
        for (final tab in ['Academics', 'Finance', 'Services', 'Home']) {
          await tester.tap(find.byTooltip(tab).first);
          await settle(tester, 12);
          expect(tester.takeException(), isNull, reason: '$tab at $scale');
        }
      }
    });
  }

  testWidgets('home shows the time-sensitive sections and hides the CGPA',
      (tester) async {
    await pumpPage(tester, const AppShell());
    expect(find.text('Your classes today'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('CGPA'), findsOneWidget);
    expect(find.text('3.67'), findsNothing);
    expect(find.text('••••'), findsOneWidget);

    final eye = find.byIcon(AppIcons.visibility).first;
    // Centre it: the floating nav bar covers the bottom edge of the screen.
    await tester.runAsync(
        () => Scrollable.ensureVisible(tester.element(eye), alignment: 0.5));
    await settle(tester, 3);
    await tester.tap(eye);
    await settle(tester, 4);
    expect(find.text('3.67'), findsOneWidget);
    // The fixture is an on-device copy, and says so.
    expect(find.textContaining('Saved copy'), findsOneWidget);
  });
}
