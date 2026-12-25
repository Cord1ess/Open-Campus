import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

const _normalText = {'phone', 'desktop'};

/// The texts that end in an ellipsis because there is no room for them.
Set<String> _cutOff(WidgetTester tester) => {
      for (final r in tester.allRenderObjects.whereType<RenderParagraph>())
        if (r.hasSize && r.size.width > 0 && r.didExceedMaxLines)
          r.text.toPlainText()
    }
      // In a month's small cell; the day opens with the whole text.
      ..remove('1st installment payment deadline');

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: name, value: page) in pages.entries) {
    for (final MapEntry(key: sizeName, value: size) in _sizes.entries) {
      testWidgets('$name lays out on a $sizeName', (tester) async {
        // Large text is what overflows; normal text also has to be whole.
        for (final scale in [if (_normalText.contains(sizeName)) 1.0, 1.3]) {
          await pumpPage(tester, page(), size: size, textScale: scale);
          expect(tester.takeException(), isNull, reason: 'text scale $scale');
          if (scale == 1.0) expect(_cutOff(tester), isEmpty);
        }
      });
    }
  }

  testWidgets('home lays out in the dark theme', (tester) async {
    await pumpPage(tester, pages['home']!(),
        size: _sizes['phone']!, dark: true);
    expect(tester.takeException(), isNull);
  });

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
    ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('the shell switches tabs on a $name', (tester) async {
      await pumpPage(tester, const AppShell(), size: size, textScale: 1.3);
      for (final tab in ['Schedule', 'Courses', 'Finance', 'Plan', 'Home']) {
        await tester.tap(find.bySemanticsLabel(tab).first);
        await settle(tester, 12);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });
  }

  testWidgets('home shows the time-sensitive sections and hides the CGPA',
      (tester) async {
    await pumpPage(tester, const AppShell());
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
    expect(find.text('CGPA'), findsOneWidget);
    expect(find.text('3.67'), findsNothing);
    expect(find.text('••••'), findsOneWidget);

    final eye = find.byIcon(AppIcons.visibility).first;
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
