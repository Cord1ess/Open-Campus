import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/auth/session_state.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/auth/login_screen.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:open_campus/main.dart';
import 'package:open_campus/shared/widgets.dart';

import 'support/fake_backend.dart';

/// What the user sees from launch to the first page, on the real app.
void main() {
  const onboarded = {'oc_onboarding_seen': true};
  late FakeBackend backend;
  late ProviderContainer c;

  Future<void> launch(WidgetTester t) async {
    t.view.physicalSize = const Size(1000, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    c = container(backend);
    await t.pumpWidget(
        UncontrolledProviderScope(container: c, child: const OpenCampusApp()));
    // Storage reads, then the cross-fade between launch stages.
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> pumpFor(WidgetTester t, Duration d) async {
    const step = Duration(milliseconds: 250);
    for (var past = Duration.zero; past < d; past += step) {
      await t.pump(step);
    }
  }

  /// Remove the app and let its timers run out.
  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    c.dispose();
    await t.pump(const Duration(minutes: 3));
  }

  setUp(() => backend = FakeBackend());

  testWidgets('a returning user sees saved data while the login still runs',
      (t) async {
    setStorage(
        prefs: {...onboarded, ...cachedHome('A')}, secure: savedLogin('A'));
    final gate = Completer<void>();
    backend.onRequest = (r) async {
      if (r.path == '/auth/login') await gate.future;
      return null;
    };
    await launch(t);

    expect(find.byType(AppShell), findsOneWidget);
    expect(c.read(homeProvider).dataOrNull?.name, 'Cached A');

    gate.complete();
    await pumpFor(t, const Duration(seconds: 2));
    expect(c.read(homeProvider).dataOrNull?.name, 'A');
    expect(backend.logins, 1);
    await close(t);
  });

  testWidgets('another account\'s data is not shown while logging in',
      (t) async {
    setStorage(
        prefs: {...onboarded, ...cachedHome('B')}, secure: savedLogin('A'));
    backend.onRequest =
        (r) => r.path == '/auth/login' ? Completer<Reply>().future : null;
    await launch(t);
    expect(find.byType(AppShell), findsNothing);
    await close(t);
  });

  testWidgets('a slow public calendar does not hold the app back', (t) async {
    setStorage(prefs: onboarded);
    backend.onRequest = (r) =>
        r.path.startsWith('/calendar') ? Completer<Reply>().future : null;
    await launch(t);
    unawaited(c.read(authControllerProvider.notifier).login('A', 'pw'));
    await pumpFor(t, const Duration(seconds: 2));
    expect(find.byType(AppShell), findsOneWidget);
    await close(t);
  });

  testWidgets('the app opens with the home page that came with the login',
      (t) async {
    setStorage(prefs: onboarded);
    Object? preload;
    backend.onRequest = (r) {
      if (r.path == '/auth/login') {
        preload = (r.data as Map)['preload'];
        return (
          200,
          {
            'token': 'token-A-1',
            'roll': 'A',
            'home': {'name': 'Student A'}
          }
        );
      }
      // UCAM hangs from here on.
      return r.path.startsWith('/student') ? Completer<Reply>().future : null;
    };
    await launch(t);
    expect(backend.count('/auth/prepare'), 1);
    unawaited(c.read(authControllerProvider.notifier).login('A', 'pw'));
    await pumpFor(t, const Duration(seconds: 1));
    expect(find.byType(AppShell), findsOneWidget);
    expect(preload, isTrue);
    final home = c.read(homeProvider) as ResData;
    expect(c.read(homeProvider).dataOrNull?.name, 'Student A');
    expect(home.loaded.freshness, Freshness.live);
    expect(backend.count('/student/home'), 0);
    await close(t);
  });

  testWidgets('coming back to the app refreshes only what has grown old',
      (t) async {
    setStorage(
        prefs: {...onboarded, ...cachedHome('A', age: Duration.zero)},
        secure: {'oc_token': '{"token": "token-A-1", "account": "A"}'});
    await launch(t);
    expect(backend.count('/student/home'), 0);
    expect(backend.count('/student/results'), 1);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await pumpFor(t, const Duration(seconds: 1));
    expect(backend.count('/student/results'), 1, reason: 'still fresh');
    await close(t);
  });

  testWidgets('signing out from a pushed page leads to the login screen',
      (t) async {
    setStorage(
        prefs: {...onboarded, ...cachedHome('A')},
        secure: {'oc_token': 'token-A-1'});
    await launch(t);
    t.state<NavigatorState>(find.byType(Navigator).first).push(
        MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('pushed page'))));
    await pumpFor(t, const Duration(seconds: 1));
    expect(find.text('pushed page'), findsOneWidget);

    c.read(sessionProvider.notifier).markExpired();
    await pumpFor(t, const Duration(seconds: 1));
    await t.tap(find.text('Log in again'));
    await pumpFor(t, const Duration(seconds: 2));

    expect(find.text('pushed page'), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    await close(t);
  });
}
