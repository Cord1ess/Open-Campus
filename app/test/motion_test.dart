import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/theme/app_theme.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/courses/courses_page.dart';
import 'package:open_campus/features/home/home_page.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

class _Probe extends StatefulWidget {
  final VoidCallback onInit;
  const _Probe(this.onInit);

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.square(dimension: 10);
}

int get _tickers => SchedulerBinding.instance.transientCallbackCount;

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('an entrance animation keeps the state of what it reveals',
      (tester) async {
    var inits = 0;
    await tester.pumpWidget(MaterialApp(
      home: Reveal(child: Reveal(index: 2, child: _Probe(() => inits++))),
    ));
    await settle(tester);
    expect(inits, 1);
  });

  testWidgets('the keyboard stays up while the login screen still animates in',
      (tester) async {
    await pumpPage(tester, const LoginScreen(), steps: 4);
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await settle(tester);
    expect(tester.testTextInput.hasAnyClients, isTrue);
  });

  testWidgets('a tab is built when first opened, and nothing moves at rest',
      (tester) async {
    await pumpPage(tester, const AppShell());
    expect(find.byType(CoursesPage, skipOffstage: false), findsNothing);
    expect(_tickers, 0);

    await tester.tap(find.bySemanticsLabel('Courses').first);
    await settle(tester);
    expect(find.byType(CoursesPage), findsOneWidget);
    expect(find.byType(HomePage, skipOffstage: false), findsOneWidget);
    expect(_tickers, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('without animations everything is in place at once',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpPage(tester, const AppShell(), steps: 1);
    await tester.pump();
    expect(find.text('Needs attention').hitTestable(), findsOneWidget);
    expect(_tickers, 0);
  });

  testWidgets('a long page builds more of itself on the way down',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: LazyColumn(
            itemCount: 100,
            itemBuilder: (_, i) =>
                SizedBox(height: 100, child: Text('item $i')),
          ),
        ),
      ),
    ));
    await settle(tester, 5);
    final before = find.byType(Text).evaluate().length;
    expect(before, lessThan(40));

    for (var i = 0; i < 40; i++) {
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -500));
      await settle(tester, 2);
    }
    expect(find.text('item 99'), findsOneWidget);
  });

  testWidgets('a list keeps the reader\'s place unless its contents change',
      (tester) async {
    Future<int> built(int count, String query) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LazyColumn(
              itemCount: count,
              contents: query,
              itemBuilder: (_, i) =>
                  SizedBox(height: 100, child: Text('item $i')),
            ),
          ),
        ),
      ));
      return find.byType(Text).evaluate().length;
    }

    await built(100, 'a');
    for (var i = 0; i < 10; i++) {
      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -500));
      await settle(tester, 2);
    }
    final before = find.byType(Text).evaluate().length;
    expect(before, greaterThan(40));
    expect(await built(99, 'a'), before);
    expect(await built(99, 'b'), lessThan(20));
  });

  testWidgets('collapsing a long list never strands the items below',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: LazyColumn(
            itemCount: 12,
            itemBuilder: (_, i) => _Collapsible('term $i'),
          ),
        ),
      ),
    ));
    await settle(tester, 5);
    expect(find.text('term 11'), findsNothing);

    // Everything built so far shrinks, until the page can't scroll any more.
    for (var i = 0; i < 8; i++) {
      await tester.ensureVisible(find.text('term $i'));
      await tester.tap(find.text('term $i'));
      await tester.pump();
    }
    await settle(tester, 5);
    expect(find.text('term 11'), findsOneWidget);
  });
}

class _Collapsible extends StatefulWidget {
  final String label;
  const _Collapsible(this.label);

  @override
  State<_Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<_Collapsible> {
  bool _open = true;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _open ? 400 : 40,
        child: Align(
          alignment: Alignment.topLeft,
          child: GestureDetector(
            onTap: () => setState(() => _open = false),
            child: Text(widget.label),
          ),
        ),
      );
}
