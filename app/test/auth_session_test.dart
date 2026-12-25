import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/auth/credential_store.dart';
import 'package:open_campus/core/auth/session_state.dart';
import 'package:open_campus/core/auth/token_storage.dart';
import 'package:open_campus/core/providers.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:open_campus/features/dashboard/dashboard_controller.dart';
import 'package:open_campus/shared/secret_value.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

class _UnreadableToken extends TokenStorage {
  @override
  Future<({String token, String? account})?> read() async =>
      throw StateError('damaged keystore entry');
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
      await auth(c).login('A', 'pw', remember: true);
      await homeName(c);
      expect(await studentKeys(), isNotEmpty);
      await (await SharedPreferences.getInstance())
          .setString('oc_v2_shared_section_catalog', '{}');

      await auth(c).logout().timeout(const Duration(seconds: 1));

      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      expect(c.read(tokenProvider), isNull);
      expect(await c.read(tokenStorageProvider).read(), isNull);
      expect(await c.read(credentialStoreProvider).read(), isNull);
      expect(await studentKeys(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('oc_v2_shared_section_catalog'), isTrue,
          reason: 'public data may stay');
    });

    for (final during in [true, false]) {
      test(
          'forgets a remembered student '
          '${during ? 'during' : 'after'} an expiry sign-out', () async {
        final c = await start();
        await auth(c).login('A', 'pw', remember: true);
        await homeName(c);
        final ended = auth(c).sessionEnded();
        if (!during) await ended;
        await auth(c).logout();
        await ended;
        expect(c.read(authControllerProvider), isA<AuthSignedOut>());
        expect(await c.read(credentialStoreProvider).read(), isNull);
        expect(await studentKeys(), isEmpty);
      });
    }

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

  group('expired session with a saved login', () {
    Future<ProviderContainer> remembered() async {
      final c = await start();
      await auth(c).login('A', 'pw', remember: true);
      return c;
    }

    test('is renewed once for all requests, unnoticed', () async {
      final c = await remembered();
      final logins = backend.logins;
      backend.deadTokens = {c.read(tokenProvider)!};
      final states = <AuthState>[];
      c.listen(authControllerProvider, (_, s) => states.add(s));

      await Future.wait([
        c.read(homeProvider.notifier).load(),
        c.read(resultsProvider.notifier).load(),
        c.read(attendanceProvider.notifier).load(),
        c.read(billProvider.notifier).load(),
      ]);

      expect(c.read(homeProvider).dataOrNull?.name, 'A');
      expect(backend.logins - logins, 1);
      expect(states, isEmpty);
    });

    test('a UCAM session that died (409) is renewed too', () async {
      final c = await remembered();
      final dead = c.read(tokenProvider);
      backend.onRequest = (r) =>
          r.path.startsWith('/student') && FakeBackend.tokenOf(r) == dead
              ? (409, {'detail': 'UCAM session expired'})
              : null;
      expect(await homeName(c), 'A');
      expect(c.read(sessionProvider), SessionStatus.active);
    });

    test('never loops when the new session is dead as well', () async {
      final c = await remembered();
      final logins = backend.logins;
      backend.onRequest =
          (r) => r.path.startsWith('/student') ? (401, {'detail': 'x'}) : null;
      await homeName(c);
      await settle();
      expect(backend.logins - logins, 1);
      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      expect(await c.read(credentialStoreProvider).read(), isNotNull,
          reason: 'the user did not log out, so the login form is prefilled');
    });

    test('backs off after a rate limit', () async {
      final c = await remembered();
      final logins = backend.logins;
      backend.deadTokens = {c.read(tokenProvider)!};
      backend.onRequest = (r) => r.path == '/auth/login'
          ? (429, {'detail': 'Too many login attempts.'})
          : null;
      for (var i = 0; i < 3; i++) {
        await c.read(homeProvider.notifier).load(force: true);
        await c.read(billProvider.notifier).load(force: true);
      }
      expect(backend.logins - logins, 1);
      expect(c.read(authControllerProvider), isA<AuthSignedIn>());
    });

    test('a rejected password forgets the login and signs out', () async {
      final c = await remembered();
      backend.deadTokens = {c.read(tokenProvider)!};
      backend.onRequest = (r) =>
          r.path == '/auth/login' ? (401, {'detail': 'Wrong password'}) : null;
      await homeName(c);
      await settle();
      final state = c.read(authControllerProvider);
      expect((state as AuthSignedOut).message, contains('saved password'));
      expect(await c.read(credentialStoreProvider).read(), isNull);
      expect(await studentKeys(), isEmpty);
    });

    test('logging out while it is being renewed stays logged out', () async {
      final c = await remembered();
      backend.deadTokens = {c.read(tokenProvider)!};
      final gate = Completer<void>();
      backend.onRequest = (r) async {
        if (r.path == '/auth/login') await gate.future;
        return null;
      };
      final load = c.read(homeProvider.notifier).load();
      await settle();
      await auth(c).logout();
      gate.complete();
      await load;
      await settle();
      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      expect(c.read(tokenProvider), isNull);
      expect(await c.read(tokenStorageProvider).read(), isNull);
      expect(
          backend.requests
              .where((r) => r.path == '/auth/logout')
              .map(FakeBackend.tokenOf),
          contains('token-A-2'),
          reason: 'the session opened meanwhile is closed again');
    });
  });

  group('expired session without a saved login', () {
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

  group('saved login', () {
    test('expires 30 days after it was typed, however often it is used',
        () async {
      setStorage(
        prefs: cachedHome('A'),
        secure: savedLogin('A', validFor: const Duration(days: 3)),
      );
      final c = await start();
      await homeName(c);
      expect(backend.logins, 1, reason: 'logged in silently');

      final saved = jsonDecode((await const FlutterSecureStorage()
          .read(key: 'oc_saved_credentials'))!) as Map;
      final expiry = DateTime.fromMillisecondsSinceEpoch(saved['exp'] as int);
      expect(expiry.difference(DateTime.now()).inDays, lessThanOrEqualTo(3));
    });

    test('replaces a stored token that can not be read', () async {
      setStorage(prefs: cachedHome('A'), secure: savedLogin('A'));
      final c = await start(overrides: [
        tokenStorageProvider.overrideWithValue(_UnreadableToken())
      ]);
      expect(await homeName(c), isNotNull);
      expect(c.read(authControllerProvider), isA<AuthSignedIn>());
      expect(backend.logins, 1);
    });

    test('an expired one is not used', () async {
      setStorage(secure: savedLogin('A', validFor: -const Duration(days: 1)));
      final c = await start();
      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      expect(backend.logins, 0);
    });

    test('where passwords must not be saved, none is kept or used', () async {
      setStorage(prefs: cachedHome('A'), secure: savedLogin('A'));
      final c = await start(
          overrides: [canSavePasswordProvider.overrideWithValue(false)]);
      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      expect(backend.logins, 0);
      expect(await CredentialStore().read(), isNull,
          reason: 'one saved by an earlier version is deleted');
      expect(await studentKeys(), isEmpty);

      await auth(c).login('A', 'pw', remember: true);
      expect(await CredentialStore().read(), isNull);
      backend.deadTokens = {c.read(tokenProvider)!};
      await homeName(c);
      await settle();
      expect(backend.logins, 1, reason: 'only the typed login');
    });
  });

  test('a storage failure does not get in the way of logging in', () async {
    final c = await start(overrides: [
      credentialStoreProvider.overrideWithValue(_BrokenCredentials()),
    ]);
    expect(await auth(c).login('A', 'pw', remember: true), isNull);
    expect(c.read(authControllerProvider), isA<AuthSignedIn>());
  });

  Map<String, String> storedToken(String account) => {
        'oc_token':
            jsonEncode({'token': 'token-$account-9', 'account': account})
      };

  test('a stored token restores the session without a login', () async {
    setStorage(prefs: cachedHome('A'), secure: storedToken('A'));
    final c = await start();
    expect((c.read(authControllerProvider) as AuthSignedIn).needsBootstrap,
        isFalse);
    expect(await homeName(c), 'A');
    expect(backend.logins, 0);
  });

  test('a stored token never opens the cached data of another student',
      () async {
    setStorage(
        prefs: cachedHome('B', age: Duration.zero), secure: storedToken('A'));
    final c = await start();
    expect((c.read(authControllerProvider) as AuthSignedIn).needsBootstrap,
        isTrue);
    expect(await homeName(c), 'A');
  });

  test('a token saved by an earlier version still works', () async {
    setStorage(
        prefs: cachedHome('B', age: Duration.zero),
        secure: {'oc_token': 'token-A-9'});
    final c = await start();
    expect(await homeName(c), 'A');
  });

  test('a remembered user keeps the session across restarts', () async {
    setStorage(
        prefs: cachedHome('A'),
        secure: {...savedLogin('A'), ...storedToken('A')});
    var c = await start();
    expect(await homeName(c), 'A');
    expect(backend.logins, 0, reason: 'the stored token still works');

    backend.deadTokens = {'token-A-9'};
    setStorage(
        prefs: cachedHome('A'),
        secure: {...savedLogin('A'), ...storedToken('A')});
    c = await start();
    expect(await homeName(c), 'A');
    expect(backend.logins, 1, reason: 'it was renewed when it turned out dead');
  });

  test('a token of someone else than the remembered user is not used',
      () async {
    setStorage(secure: {...savedLogin('A'), ...storedToken('B')});
    final c = await start();
    expect(await homeName(c), 'A');
  });
}

class _BrokenCredentials extends CredentialStore {
  @override
  Future<void> save(String studentId, String password) async =>
      throw Exception('keystore locked');
}
