import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/providers.dart';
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

  group('the password', () {
    for (final canSave in [true, false]) {
      final where = canSave ? 'on a phone' : 'in a browser';
      testWidgets('is described truthfully $where', (tester) async {
        final overrides = [canSavePasswordProvider.overrideWithValue(canSave)];
        for (final page in [
          const LoginScreen(),
          const ProfilePage(),
          pages['onboarding']!(),
        ]) {
          await pumpPage(tester, page,
              size: const Size(390, 5000), overrides: overrides);
          if (find.text('Next').evaluate().isNotEmpty) {
            await tester.tap(find.text('Next'));
            await settle(tester, 10);
          }
          expect(find.textContaining('only if you choose to stay signed in'),
              canSave ? findsWidgets : findsNothing,
              reason: '$page');
          expect(find.textContaining('Your password is never saved.'),
              canSave ? findsNothing : findsWidgets,
              reason: '$page');
        }
      });

      testWidgets('can${canSave ? '' : 'not'} be kept $where', (tester) async {
        await pumpPage(tester, const LoginScreen(),
            overrides: [canSavePasswordProvider.overrideWithValue(canSave)]);
        expect(find.byType(CheckboxListTile),
            canSave ? findsOneWidget : findsNothing);
      });
    }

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
