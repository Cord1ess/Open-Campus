import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/app_info.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/profile/profile_page.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_url_launcher.dart';
import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('openExternal', () {
    late BuildContext context;
    Future<void> show(WidgetTester tester) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(builder: (c) {
              context = c;
              return const SizedBox();
            }),
          ),
        ));

    testWidgets('opens web links', (tester) async {
      final opened = fakeUrlLauncher(tester);
      await show(tester);
      await openExternal(context, ' https://example.edu/a ');
      expect(opened, ['https://example.edu/a']);
    });

    testWidgets('refuses other schemes and broken links', (tester) async {
      final opened = fakeUrlLauncher(tester);
      await show(tester);
      for (final url in [
        'javascript:alert(1)',
        'intent://x#Intent;end',
        'file:///etc/passwd',
        'tel:123',
        '/relative',
        'http://[bad',
        '',
      ]) {
        await openExternal(context, url);
        await tester.pump();
        expect(find.byType(SnackBar), findsOneWidget, reason: url);
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        await tester.pump();
      }
      expect(opened, isEmpty);

      await openExternal(context, 'tel:123', schemes: {'tel'});
      expect(opened, ['tel:123']);
    });

    testWidgets('says so when nothing can open the link', (tester) async {
      fakeUrlLauncher(tester, works: false);
      await show(tester);
      await openExternal(context, 'https://example.edu', failure: 'No luck.');
      await tester.pump();
      expect(find.text('No luck.'), findsOneWidget);
    });
  });

  testWidgets('a problem is reported with the version and nothing personal',
      (tester) async {
    final opened = fakeUrlLauncher(tester);
    await pumpPage(tester, const ProfilePage(), size: const Size(390, 5000));
    await tester.tap(find.text('Report a problem'));
    await tester.pump();
    expect(opened, [
      'https://github.com/Cord1ess/Open-Campus/issues/new'
          '?template=problem.yml&version=${AppInfo.version}%20app'
    ]);
    // GitHub ignores what the form has no field for.
    final form =
        File('../.github/ISSUE_TEMPLATE/problem.yml').readAsStringSync();
    expect(form, contains('id: version'));
  });

  group('the password', () {
    testWidgets('is never saved, and every page says so', (tester) async {
      for (final page in [
        const LoginScreen(),
        const ProfilePage(),
        pages['onboarding']!(),
      ]) {
        await pumpPage(tester, page, size: const Size(390, 5000));
        if (find.text('Next').evaluate().isNotEmpty) {
          await tester.tap(find.text('Next'));
          await settle(tester, 10);
        }
        expect(
            find.textContaining('Your password is never saved.'), findsWidgets,
            reason: '$page');
        expect(find.byType(CheckboxListTile), findsNothing, reason: '$page');
      }
    });

    testWidgets('fields form one group for password managers', (tester) async {
      await pumpPage(tester, const LoginScreen());
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      final fields = (tester.testTextInput.setClientArgs!['fields'] as List)
          .cast<Map<Object?, Object?>>();
      expect([
        for (final f in fields)
          ((f['autofill']! as Map)['hints'] as List).single,
      ], [
        AutofillHints.username,
        AutofillHints.password
      ]);
    });
  });
}
