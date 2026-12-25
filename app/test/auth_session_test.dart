import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/auth/session_state.dart';
import 'package:open_campus/core/auth/token_storage.dart';
import 'package:open_campus/core/providers.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/shared/secret_value.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

class _BrokenStorage extends TokenStorage {
  static Never _fail() => throw StateError('locked keystore');

  @override
  Future<({String token, String? account})?> read() async => _fail();
  @override
  Future<void> save(String token, String account) async => _fail();
  @override
  Future<void> clear() async => _fail();
  @override
  Future<void> deleteSavedPassword() async => _fail();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBackend backend;
  setUp(() {
    setStorage();
    backend = FakeBackend();
  });

  Future<ProviderContainer> start({List<Override> overrides = const []}) async {
    final c = container(backend, overrides: overrides);
    addTearDown(c.dispose);
    c.read(authControllerProvider);
    await settle();
    return c;
  }

  AuthController auth(ProviderContainer c) =>
      c.read(authControllerProvider.notifier);
  Future<String?> homeName(ProviderContainer c) async {
    await c.read(homeProvider.notifier).load();
    return c.read(homeProvider).dataOrNull?.name;
  }

  Future<Set<String>> studentKeys() async =>
      (await SharedPreferences.getInstance())
          .getKeys()
          .where((k) => k.startsWith('oc_v2_student_') || k == 'oc_v2_owner')
          .toSet();

  group('one student after another', () {
    test('nothing of the first is left in memory', () async {
      backend.onRequest = (r) => r.path.startsWith('/student/marks/courses')
          ? (
              200,
              [
                {'value': '1', 'label': FakeBackend.tokenOf(r)!.split('-')[1]}
              ]
            )
          : null;
      final c = await start();
      await auth(c).login('A', 'pw');
      expect(await homeName(c), 'A');
      expect(
          (await c.read(markCoursesProvider('261').future)).single.label, 'A');
      c.read(revealedSecretsProvider.notifier).state = {Secrets.cgpa};

      await auth(c).logout();
      await auth(c).login('B', 'pw');

      expect(c.read(homeProvider).dataOrNull, isNull);
      expect(await homeName(c), 'B');
      expect(
          (await c.read(markCoursesProvider('261').future)).single.label, 'B');
      expect(c.read(revealedSecretsProvider), isEmpty);
    });

    test('a cache that belongs to someone else is never shown', () async {
      setStorage(prefs: cachedHome('A', age: Duration.zero));
      final c = await start();
      await auth(c).login('B', 'pw');
      backend.onRequest = (_) => (502, {'detail': 'down'});
      expect(await homeName(c), isNull);
    });

    test('a reply that arrives after logout reaches neither screen nor disk',
        () async {
      final gate = Completer<void>();
      final c = await start();
      await auth(c).login('A', 'pw');
      backend.onRequest = (r) async {
        if (r.path == '/student/home') await gate.future;
        return null;
      };
      final load = c.read(homeProvider.notifier).load();
      await settle();
      expect(backend.count('/student/home'), 1);

      await auth(c).logout();
      gate.complete();
      await load;
      await settle();

      expect(c.read(homeProvider).dataOrNull, isNull);
      expect(await studentKeys(), isEmpty);
    });

    test('a late 401 of the first does not sign the second out', () async {
      final gate = Completer<void>();
      final c = await start();
      await auth(c).login('A', 'pw');
      backend.onRequest = (r) async {
        if (FakeBackend.tokenOf(r) != 'token-A-1' ||
            !r.path.startsWith('/student')) {
          return null;
        }
        await gate.future;
        return (401, {'detail': 'x'});
      };
      final load = c.read(homeProvider.notifier).load();
      await settle();
      await auth(c).logout();
      await auth(c).login('B', 'pw');
      gate.complete();
      await load;
      await settle();
      expect(c.read(authControllerProvider), isA<AuthSignedIn>());
      expect(c.read(tokenProvider), 'token-B-2');
    });
  });

  group('logout', () {
    test('is complete at once although the server does not answer', () async {
      backend.onRequest =
          (r) => r.path == '/auth/logout' ? Completer<Reply>().future : null;
      final c = await start();
      await auth(c).login('A', 'pw');
      await homeName(c);
      expect(await studentKeys(), isNotEmpty);
      await (await SharedPreferences.getInstance())
          .setString('oc_v2_shared_section_catalog', '{}');

      await auth(c).logout().timeout(const Duration(seconds: 1));

      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      expect(c.read(tokenProvider), isNull);
      expect(await c.read(tokenStorageProvider).read(), isNull);
      expect(await studentKeys(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('oc_v2_shared_section_catalog'), isTrue,
          reason: 'public data may stay');
    });

    test('revokes the token it had, exactly once', () async {
      final c = await start();
      await auth(c).login('A', 'pw');
      await Future.wait([auth(c).logout(), auth(c).logout()]);
      await settle();
      final calls = backend.requests.where((r) => r.path == '/auth/logout');
      expect(calls.map(FakeBackend.tokenOf), ['token-A-1']);
    });

    testWidgets('gives up on an unresponsive server', (tester) async {
      backend.onRequest = (r) => Completer<Reply>().future;
      final c = container(backend);
      var done = false;
      unawaited(c.read(apiClientProvider).logout('t').then((_) => done = true));
      await tester.pump(const Duration(seconds: 11));
      expect(done, isTrue);
      c.dispose();
      await tester.pump(const Duration(minutes: 3));
    });

    test('clears the calendar reminders', () async {
      setStorage(prefs: {
        'oc_calendar_reminders': ['x|y|z']
      });
      final c = await start();
      await auth(c).login('A', 'pw');
      await auth(c).logout();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('oc_calendar_reminders'), isEmpty);
    });
  });

  group('expired session', () {
    test('a dead token goes to the login screen and wipes the data', () async {
      final c = await start();
      await auth(c).login('A', 'pw');
      await homeName(c);
      backend.deadTokens = {c.read(tokenProvider)!};
      await c.read(homeProvider.notifier).load(force: true);
      await settle();
      expect(
          (c.read(authControllerProvider) as AuthSignedOut).message, isNotNull);
      expect(backend.logins, 1);
      expect(await studentKeys(), isEmpty);
    });

    test('a dead UCAM session keeps the copy and asks to log in again',
        () async {
      final c = await start();
      await auth(c).login('A', 'pw');
      await homeName(c);
      backend.onRequest =
          (r) => r.path == '/student/home' ? (409, {'detail': 'x'}) : null;
      await c.read(homeProvider.notifier).load(force: true);
      final state = c.read(homeProvider);
      expect(state, isA<ResData>());
      expect((state as ResData).sessionExpired, isTrue);
      expect(c.read(sessionProvider), SessionStatus.expired);
    });
  });

  test('a password saved by an earlier version is deleted and never used',
      () async {
    setStorage(
        prefs: cachedHome('A'),
        secure: {'oc_saved_credentials': '{"id":"A","pw":"x","exp":9e15}'});
    final c = await start();
    expect(c.read(authControllerProvider), isA<AuthSignedOut>());
    expect(backend.logins, 0);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
    expect(await studentKeys(), isEmpty);
  });

  test('a login leaves no password on the device', () async {
    const password = 'my-ucam-password';
    final c = await start();
    await auth(c).login('A', password);
    await homeName(c);
    final prefs = await SharedPreferences.getInstance();
    final stored = [
      ...(await const FlutterSecureStorage().readAll()).values,
      for (final key in prefs.getKeys()) '${prefs.get(key)}',
    ];
    expect(stored, isNotEmpty);
    expect(stored.join(), isNot(contains(password)));
  });

  test('a storage failure does not get in the way of logging in', () async {
    final c = await start(
        overrides: [tokenStorageProvider.overrideWithValue(_BrokenStorage())]);
    expect(c.read(authControllerProvider), isA<AuthSignedOut>());
    expect(await auth(c).login('A', 'pw'), isNull);
    expect(c.read(authControllerProvider), isA<AuthSignedIn>());
    await auth(c).logout();
    expect(c.read(authControllerProvider), isA<AuthSignedOut>());
  });

  test('a stored token restores the session without a login', () async {
    setStorage(prefs: cachedHome('A'), secure: storedToken('A'));
    final c = await start();
    expect(c.read(authControllerProvider), isA<AuthSignedIn>());
    expect(await homeName(c), 'A');
    expect(backend.logins, 0);
  });

  test('a stored token never opens the cached data of another student',
      () async {
    setStorage(
        prefs: cachedHome('B', age: Duration.zero), secure: storedToken('A'));
    final c = await start();
    expect(c.read(authControllerProvider), isA<AuthSignedIn>());
    expect(await homeName(c), 'A');
  });

  test('a token saved by an earlier version still works', () async {
    setStorage(
        prefs: cachedHome('B', age: Duration.zero),
        secure: {'oc_token': 'token-A-9'});
    final c = await start();
    expect(await homeName(c), 'A');
  });
}
