import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/theme/app_theme.dart';
import 'package:open_campus/features/academics/class_routine_page.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/dashboard/dashboard_page.dart';
import 'package:open_campus/features/hubs/academics_hub.dart';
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

  testWidgets('a tab is built when first opened and rests while hidden',
      (tester) async {
    await pumpPage(tester, const AppShell());
    expect(find.byType(AcademicsHub, skipOffstage: false), findsNothing);
    expect(_tickers, greaterThan(0), reason: 'the shapes on Home turn');

    await tester.tap(find.byTooltip('Academics').first);
    await settle(tester);
    expect(find.byType(AcademicsHub), findsOneWidget);
    expect(find.byType(DashboardPage, skipOffstage: false), findsOneWidget);
    expect(_tickers, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('decoration stops once it is scrolled off the screen',
      (tester) async {
    await pumpPage(tester, const AppShell());
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await settle(tester, 30);
    expect(_tickers, 0);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 900));
    await settle(tester, 30);
    expect(_tickers, greaterThan(0));
  });

  testWidgets('moving decoration repaints only itself', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        // Below a LayoutBuilder a rebuild would mean laying out everything.
        body: LayoutBuilder(
          builder: (_, __) => Column(children: [
            const LiveDot(color: Colors.red),
            const SpinningShape(size: 40, color: Colors.blue, bob: 3),
            for (var i = 0; i < 20; i++) Text('row $i'),
          ]),
        ),
      ),
    ));
    await settle(tester, 5);
    var painted = 0, rebuilt = 0;
    debugOnProfilePaint = (_) => painted++;
    debugOnRebuildDirtyWidget = (_, __) => rebuilt++;
    await tester.pump(const Duration(milliseconds: 16));
    debugOnProfilePaint = null;
    debugOnRebuildDirtyWidget = null;
    expect(painted, inInclusiveRange(2, 6));
    expect(rebuilt, 0);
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

  testWidgets('the class routine has no timers left after it closes',
      (tester) async {
    await pumpPage(tester, const ClassRoutinePage());
    await tester.pumpWidget(const SizedBox());
    // The test framework fails the test if a timer is still pending.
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
