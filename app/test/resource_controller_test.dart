import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/api/api_client.dart';
import 'package:open_campus/core/cache/local_cache.dart';
import 'package:open_campus/core/providers.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

class _FullStorage extends LocalCache {
  @override
  Future<void> put(String resource, Map<String, dynamic> json,
          {bool shared = false}) async =>
      throw Exception('QuotaExceededError');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBackend backend;
  setUp(() {
    setStorage();
    backend = FakeBackend();
  });

  Future<ProviderContainer> signedIn(
      {List<Override> overrides = const []}) async {
    final c = container(backend, overrides: overrides);
    addTearDown(c.dispose);
    c.read(authControllerProvider);
    await settle();
    await c.read(authControllerProvider.notifier).login('A', 'pw');
    return c;
  }

  Future<void> store(String resource, Object? data) async =>
      (await SharedPreferences.getInstance()).setString(
          'oc_v2_student_$resource',
          jsonEncode({
            'owner': 'A',
            'fetched_at': '2026-01-01T00:00:00',
            'data': data,
          }));

  test('live data shows even when it cannot be saved', () async {
    final c = await signedIn(overrides: [
      localCacheProvider.overrideWithValue(_FullStorage()),
    ]);
    await c.read(homeProvider.notifier).load();
    expect(c.read(homeProvider).dataOrNull?.name, 'A');
  });

  for (final (what, data) in [
    ('is not an object', [1, 2]),
    ('has an unexpected shape', {'semesters': 'none', 'latest_cgpa': '3.5'}),
  ]) {
    test('a saved copy that $what does not leave the page loading', () async {
      final c = await signedIn();
      await store('results', data);
      backend.onRequest = (_) => (502, {'detail': 'UCAM is down'});
      await c.read(resultsProvider.notifier).load();
      expect(c.read(resultsProvider), isNot(isA<ResLoading>()));
    });
  }

  test('a failed refresh keeps the saved copy and says why', () async {
    final c = await signedIn();
    await store('home', {'name': 'Saved'});
    backend.onRequest = (_) => (502, {'detail': 'UCAM is down'});
    await c.read(homeProvider.notifier).load();
    final state = c.read(homeProvider) as ResData;
    expect(c.read(homeProvider).dataOrNull?.name, 'Saved');
    expect(state.staleReason, 'UCAM is down');
  });

  group('requests per failed load', () {
    for (final (status, expected) in [(502, 2), (503, 2), (429, 1), (404, 1)]) {
      test('$status: $expected', () async {
        final c = await signedIn();
        backend.onRequest = (_) => (status, {'detail': 'x'});
        await c.read(homeProvider.notifier).load();
        expect(backend.count('/student/home'), expected);
        expect(c.read(homeProvider), isA<ResError>());
      });
    }

    test('an unreadable reply: 1', () async {
      final c = await signedIn();
      backend.onRequest = (_) => (200, [1]);
      await c.read(homeProvider.notifier).load();
      expect(backend.count('/student/home'), 1);
    });

    test('opening the page again right after a failure adds none', () async {
      final c = await signedIn();
      backend.onRequest = (_) => (502, {'detail': 'x'});
      await c.read(homeProvider.notifier).ensureLoaded();
      await c.read(homeProvider.notifier).ensureLoaded();
      expect(backend.count('/student/home'), 2);
    });
  });

  test('concurrent loads share a request; a refresh is never swallowed',
      () async {
    final c = await signedIn();
    final home = c.read(homeProvider.notifier);
    await Future.wait([home.load(), home.ensureLoaded(), home.load()]);
    expect(backend.count('/student/home'), 1);
    await home.load();
    expect(backend.count('/student/home'), 1, reason: 'still fresh');
    await Future.wait([home.load(), home.load(force: true)]);
    expect(backend.count('/student/home'), 2);
  });

  test('the academic calendar loads itself, is saved and outlives a logout',
      () async {
    final calendar = {
      'calendars': [
        {
          'term': 'Fall 2026',
          'program': 'Undergraduate',
          'events': [
            {'event': 'Classes start', 'start_date': '2026-10-01'},
            {'event': 'To be announced', 'start_date': null},
          ],
        },
      ],
    };
    backend.onRequest =
        (r) => r.path == '/calendar/academic' ? (200, calendar) : null;
    final c = await signedIn();
    c.read(academicCalendarProvider);
    await settle();
    final events =
        c.read(academicCalendarProvider).dataOrNull!.calendars.single.events;
    expect(events.map((e) => e.title), ['Classes start'],
        reason: 'an event without a date has no place in a calendar');
    await c.read(authControllerProvider.notifier).logout();

    // Next launch, offline and signed out.
    final offline = FakeBackend()..onRequest = (_) => (502, {'detail': 'x'});
    final next = container(offline);
    addTearDown(next.dispose);
    next.read(academicCalendarProvider);
    await settle();
    expect(next.read(academicCalendarProvider).dataOrNull?.calendars,
        hasLength(1));
    expect(offline.requests, isEmpty, reason: 'the copy is still fresh');
  });

  test('a failure to list trimesters is an error, not an empty list', () async {
    final c = await signedIn();
    backend.onRequest = (_) => (502, {'detail': 'UCAM is down'});
    await expectLater(
        c.read(markTrimestersProvider.future),
        throwsA(
            isA<ApiException>().having((e) => '$e', 'text', 'UCAM is down')));
  });

  test('without a session nothing is requested', () async {
    final c = container(backend);
    addTearDown(c.dispose);
    c.read(authControllerProvider);
    await settle();
    await c.read(homeProvider.notifier).load();
    expect(backend.requests, isEmpty);
  });
}
