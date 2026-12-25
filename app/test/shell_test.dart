import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/courses/course_page.dart';
import 'package:open_campus/features/finance/finance_page.dart';
import 'package:open_campus/features/home/home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(find.bySemanticsLabel(name).last);
    await settle(tester);
  }

  testWidgets('a tab keeps its page until it is chosen again', (tester) async {
    await pumpPage(tester, pages['course']!());
    expect(find.byType(CoursePage), findsOneWidget);

    await tab(tester, 'Finance');
    expect(find.byType(FinancePage), findsOneWidget);
    expect(find.byType(CoursePage), findsNothing);

    await tab(tester, 'Courses');
    expect(find.byType(CoursePage), findsOneWidget);
    await tab(tester, 'Courses');
    expect(find.byType(CoursePage), findsNothing);
  });

  testWidgets('back leaves a page, then the tab, then the app', (tester) async {
    await pumpPage(tester, pages['course']!());
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(CoursePage), findsNothing);
    expect(find.byType(HomePage), findsNothing);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(HomePage), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
  });
}
