import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/theme/app_theme.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/common/app_preview.dart';
import 'package:open_campus/features/onboarding/onboarding_screen.dart';
import 'package:open_campus/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

/// The screens before the app, at the real sizes of devices.
const _sizes = <String, Size>{
  'small phone': Size(320, 568),
  'compact phone': Size(360, 640),
  'phone': Size(390, 844),
  'large phone': Size(430, 932),
  'phone on its side': Size(844, 390),
  'small phone on its side': Size(640, 360),
  'tablet': Size(768, 1024),
  'laptop': Size(1280, 720),
  'desktop': Size(1920, 1080),
};

/// A server that never answers.
class _Waiting extends AuthController {
  final attempts = <(String, String)>[];
  _Waiting(super.ref) {
    state = const AuthSignedOut();
  }

  @override
  Future<void> restore() async {}

  @override
  Future<String?> login(String studentId, String password) {
    attempts.add((studentId, password));
    return Completer<String?>().future;
  }
}

/// The texts outside the pictures that end in an ellipsis.
Set<String> _cutOff(WidgetTester tester) => {
      for (final r in tester.allRenderObjects.whereType<RenderParagraph>())
        if (r.hasSize && r.size.width > 0 && r.didExceedMaxLines)
          r.text.toPlainText()
    };

void main() {
  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late _Waiting auth;
  Future<void> show(WidgetTester tester, Widget page, Size size,
          {double scale = 1, bool dark = false}) =>
      pumpPage(tester, page,
          size: size,
          textScale: scale,
          dark: dark,
          overrides: [
            authControllerProvider.overrideWith((ref) => auth = _Waiting(ref))
          ]);

  Future<void> openKeyboard(WidgetTester tester, Finder field) async {
    await tester.showKeyboard(field);
    tester.view.viewInsets =
        FakeViewPadding(bottom: tester.view.physicalSize.height * 0.42);
    addTearDown(tester.view.resetViewInsets);
    await settle(tester, 10);
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final scale in [1.0, 1.3]) {
      final at = 'on a $name with text at $scale';

      testWidgets('onboarding fits $at', (tester) async {
        var done = 0;
        await show(tester, OnboardingScreen(onDone: () => done++), size,
            scale: scale, dark: scale > 1);
        for (final action in ['Next', 'Next', 'Get started']) {
          expect(tester.takeException(), isNull);
          expect(_cutOff(tester), isEmpty);
          // In reach without scrolling.
          expect(find.text(action).hitTestable(), findsOneWidget);
          await tester.tap(find.text(action));
          await settle(tester, 12);
        }
        expect(done, 1);
      });

      testWidgets('login fits $at', (tester) async {
        await show(tester,
            const LoginScreen(message: 'Invalid student ID or password.'), size,
            scale: scale, dark: scale > 1);
        expect(tester.takeException(), isNull);
        expect(_cutOff(tester), isEmpty);
        expect(find.text('Invalid student ID or password.'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '000');
        await openKeyboard(tester, find.byType(TextField).last);
        expect(tester.takeException(), isNull);
        expect(find.byType(TextField).last.hitTestable(), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'made-up');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        tester.view.resetViewInsets();
        await settle(tester, 70);
        expect(auth.attempts, [('000', 'made-up')]);
        expect(find.text('Signing in…'), findsOneWidget);
        expect(find.textContaining('Waiting for UCAM'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('on a phone the whole login is there at once', (tester) async {
    for (final name in ['compact phone', 'phone', 'large phone']) {
      await show(tester, const LoginScreen(), _sizes[name]!);
      expect(find.byType(DayPreview), findsOneWidget, reason: name);
      expect(find.text('Sign in').hitTestable(), findsOneWidget, reason: name);
      expect(find.textContaining('independent, unofficial app').hitTestable(),
          findsOneWidget,
          reason: name);
      // The button stays above the keyboard.
      await openKeyboard(tester, find.byType(TextField).last);
      expect(find.text('Sign in').hitTestable(), findsOneWidget, reason: name);
      tester.view.resetViewInsets();
    }
  });

  testWidgets('a wide window has the picture and the form side by side',
      (tester) async {
    for (final name in ['laptop', 'desktop', 'phone on its side']) {
      await show(tester, const LoginScreen(), _sizes[name]!);
      final picture = tester.getRect(find.byType(DayPreview));
      final form = tester.getRect(find.byType(TextField).first);
      expect(picture.right, lessThan(form.left), reason: name);
      expect(picture.top, lessThan(form.bottom), reason: name);
    }
  });

  testWidgets('turning the device keeps the step', (tester) async {
    await show(tester, OnboardingScreen(onDone: () {}), const Size(390, 844));
    await tester.tap(find.text('Next'));
    await settle(tester, 12);
    for (final size in [const Size(844, 390), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      await settle(tester, 12);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.byType(PathPreview).hitTestable(at: Alignment.topLeft),
          findsNothing);
      expect(find.byType(PathPreview), findsOneWidget);
    }
  });

  testWidgets('turning the device keeps what is typed and focused',
      (tester) async {
    for (final sizes in [
      (const Size(390, 844), const Size(844, 390)),
      (const Size(768, 1024), const Size(1024, 768)),
    ]) {
      await show(tester, const LoginScreen(), sizes.$1);
      await tester.enterText(find.byType(TextField).first, '000');
      tester.view.physicalSize = sizes.$2;
      await settle(tester, 5);
      expect(find.text('000'), findsOneWidget);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      expect(FocusManager.instance.primaryFocus?.context?.widget,
          isNot(isA<FocusScope>()));
    }
  });

  testWidgets('pictures and words move together', (tester) async {
    await show(tester, OnboardingScreen(onDone: () {}), const Size(390, 844));
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await settle(tester, 12);
    expect(find.text('2 of 3'), findsOneWidget);
    await tester.fling(find.text('2 of 3'), const Offset(-200, 0), 1000);
    await settle(tester, 12);
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.byType(WeekPreview), findsOneWidget);
    await tester.fling(find.text('3 of 3'), const Offset(200, 0), 1000);
    await settle(tester, 12);
    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('pressing Next twice at once goes two steps', (tester) async {
    await show(tester, OnboardingScreen(onDone: () {}), const Size(390, 844));
    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('Next'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('3 of 3'), findsOneWidget);
    }
  });

  testWidgets('Tab goes through the login in order and skips the picture',
      (tester) async {
    await show(tester, const LoginScreen(), const Size(1280, 800));
    final stops = <Rect>[];
    for (var i = 0; i < 5; i++) {
      FocusManager.instance.primaryFocus!.nextFocus();
      await tester.pump();
      stops.add(FocusManager.instance.primaryFocus!.rect);
    }
    await settle(tester, 2);
    expect(stops[0].overlaps(tester.getRect(find.byIcon(AppIcons.settings))),
        isTrue);
    expect(stops[1].overlaps(tester.getRect(find.byType(TextField).first)),
        isTrue);
    expect(
        stops[2].overlaps(tester.getRect(find.byType(TextField).last)), isTrue);
    expect(stops[3].overlaps(tester.getRect(find.byIcon(AppIcons.visibility))),
        isTrue);
    expect(stops[4].overlaps(tester.getRect(find.text('Sign in'))), isTrue);
  });

  testWidgets('a screen reader hears one description of a picture',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, const LoginScreen(), const Size(390, 844));
    expect(find.bySemanticsLabel(RegExp('^Example of the home page')),
        findsOneWidget);
    expect(find.bySemanticsLabel('Data Structures'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Student ID')), findsOneWidget);
    expect(find.byTooltip('Show password'), findsOneWidget);
    semantics.dispose();
  });

  test('words on the stage are readable in every theme', () {
    for (final theme in [
      AppTheme.light(),
      AppTheme.dark(),
      AppTheme.dark(black: true),
    ]) {
      final p = theme.extension<AppPalette>()!;
      final s = theme.colorScheme;
      for (final tone in [StatusTone.accent, StatusTone.info]) {
        final c = p.tone(tone);
        final light = s.brightness == Brightness.light;
        final lighter = Color.alphaBlend(
            Colors.white.withValues(alpha: light ? 0.3 : 0.04), c.card);
        for (final fill in [c.card, lighter]) {
          expect(contrastRatio(c.onCard, fill), greaterThanOrEqualTo(4.5));
        }
      }
      expect(
          contrastRatio(s.onTertiary, s.tertiary), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(s.onSurfaceVariant, s.surface),
          greaterThanOrEqualTo(4.5));
      expect(contrastRatio(s.onSurfaceVariant, p.canvas),
          greaterThanOrEqualTo(4.5));
      expect(contrastRatio(s.onSecondaryContainer, s.secondaryContainer),
          greaterThanOrEqualTo(4.5));
    }
  });
}
