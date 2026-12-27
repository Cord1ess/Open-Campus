import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/providers.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/auth/idle_sign_out.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:open_campus/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  group('the timer', () {
    late DateTime now;
    late int calls;
    late IdleTimer timer;

    void start() {
      now = DateTime(2026);
      calls = 0;
      timer = IdleTimer(() => calls++, now: () => now);
      addTearDown(timer.dispose);
    }

    Future<void> pass(WidgetTester t, Duration d) async {
      now = now.add(d);
      await t.pump(d);
    }

    testWidgets('calls once when nobody used the app', (t) async {
      start();
      await pass(t, IdleTimer.limit - const Duration(seconds: 1));
      expect(calls, 0);
      await pass(t, const Duration(seconds: 1));
      expect(calls, 1);
      await pass(t, IdleTimer.limit * 3);
      expect(calls, 1);
    });

    testWidgets('starts again with a touch, a mouse move and a key', (t) async {
      await t.pumpWidget(const SizedBox.expand());
      start();
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final use in [
        () => t.tapAt(const Offset(9, 9)),
        () => mouse.moveTo(const Offset(50, 50)),
        () => t.sendKeyEvent(LogicalKeyboardKey.keyA),
      ]) {
        await pass(t, const Duration(minutes: 14));
        await use();
        expect(calls, 0);
      }
      await pass(t, const Duration(minutes: 14));
      expect(calls, 0);
      await pass(t, const Duration(minutes: 1));
      expect(calls, 1);
    });

    testWidgets('a touch after the computer slept comes too late', (t) async {
      await t.pumpWidget(const SizedBox.expand());
      start();
      now = now.add(const Duration(hours: 2)); // no timer ran meanwhile
      await t.tapAt(const Offset(9, 9));
      expect(calls, 1);
    });
  });

  group('the app', () {
    late FakeBackend backend;
    late ProviderContainer c;
    late DateTime now;

    Future<Set<String>> traces() async =>
        (await SharedPreferences.getInstance())
            .getKeys()
            .where((k) => k.startsWith('oc_v2_student_') || k == 'oc_v2_owner')
            .toSet();

    Future<void> leaveAlone(WidgetTester t) async {
      now = now.add(IdleTimer.limit);
      await t.pump(IdleTimer.limit);
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> launch(WidgetTester t, {required bool shared}) async {
      setStorage(
          prefs: {'oc_onboarding_seen': true, ...cachedHome('A')},
          secure: storedToken('A'));
      backend = FakeBackend();
      now = DateTime(2026);
      c = container(backend, overrides: [
        sharedDeviceProvider.overrideWithValue(shared),
        idleClockProvider.overrideWithValue(() => now),
      ]);
      await t.pumpWidget(UncontrolledProviderScope(
          container: c, child: const OpenCampusApp()));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(AppShell), findsOneWidget);
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      c.dispose();
      await t.pump(const Duration(minutes: 3));
    }

    testWidgets('in a browser, being left alone removes everything', (t) async {
      await launch(t, shared: true);
      expect(await traces(), isNotEmpty);
      await leaveAlone(t);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.textContaining('nobody used the app'), findsOneWidget);
      expect(c.read(tokenProvider), isNull);
      expect(await traces(), isEmpty);
      expect(backend.count('/auth/logout'), 1);
      await close(t);
    });

    testWidgets('on a phone, nobody is signed out', (t) async {
      await launch(t, shared: false);
      await leaveAlone(t);
      expect(find.byType(AppShell), findsOneWidget);
      expect(backend.count('/auth/logout'), 0);
      await close(t);
    });

    testWidgets('a session that ended leaves no ID behind in a browser',
        (t) async {
      for (final shared in [true, false]) {
        await launch(t, shared: shared);
        await c.read(authControllerProvider.notifier).sessionEnded();
        expect(await traces(), shared ? isEmpty : {'oc_v2_owner'});
        await close(t);
      }
    });
  });
}
