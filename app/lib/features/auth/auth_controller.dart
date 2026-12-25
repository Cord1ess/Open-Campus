import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session_state.dart';
import '../../core/providers.dart';
import '../academics/calendar_reminders.dart';

/// Auth state for the app.
sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthSignedOut extends AuthState {
  /// Why the user is on the login screen, if it wasn't their own choice.
  final String? message;
  const AuthSignedOut({this.message});
}

class AuthSignedIn extends AuthState {
  /// Empty after restoring a token of an earlier version, until home loads.
  final String roll;

  /// Whether to hold the shell back until the first data load. True after an
  /// interactive login or when nothing is cached; false when saved data can be
  /// shown right away and refreshed behind it.
  final bool needsBootstrap;

  const AuthSignedIn(this.roll, {this.needsBootstrap = false});
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(ref)..restore();
});

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._ref) : super(const AuthLoading());
  final Ref _ref;

  static const _endedMessage = 'Your session ended. Please log in again.';

  /// A session that dies this soon after being renewed is not worth renewing
  /// again; the user is asked to log in instead.
  static const _minSessionLife = Duration(minutes: 5);
  static const _retryDelay = Duration(seconds: 30);

  Future<SessionRenewal>? _renewal;
  DateTime? _renewedAt;
  DateTime? _nextRenewal;
  Future<void>? _signingOut;
  bool _forgetting = false;

  /// Restore the session on app start. Never throws: a storage failure lands
  /// the user on the login screen.
  ///
  /// A stored token is used as it is. The server forgets it after about an hour;
  /// the first request then renews it with the saved login, or ends the session if
  /// there is none. Without a token, a remembered user is logged in again: behind
  /// their saved data if it is on the device, else before anything is shown.
  Future<void> restore() async {
    try {
      final cache = _ref.read(localCacheProvider);
      final saved = await _ref.read(credentialStoreProvider).read();
      final stored = await _storedToken();
      // A token of anyone but the remembered student isn't theirs to use.
      final token =
          saved == null || stored?.account == saved.id ? stored?.token : null;
      final account = saved?.id ?? stored?.account;
      final cached = account != null && await cache.resume(account);

      if (token != null) {
        _ref.read(tokenProvider.notifier).state = token;
        state = AuthSignedIn(account ?? '', needsBootstrap: !cached);
      } else if (saved == null) {
        // Nobody is signed in or remembered (e.g. the browser tab was closed),
        // so nothing of theirs stays behind either.
        await cache.clearStudentData();
        state = const AuthSignedOut();
      } else if (cached) {
        state = AuthSignedIn(saved.id);
        unawaited(renewSession());
      } else {
        await _loginWithSaved(saved.id, saved.password);
      }
    } catch (_) {
      state = const AuthSignedOut();
    }
  }

  /// An unreadable token is as good as none: the saved login can replace it.
  Future<({String token, String? account})?> _storedToken() async {
    try {
      return await _ref.read(tokenStorageProvider).read();
    } catch (_) {
      return null;
    }
  }

  Future<void> _loginWithSaved(String studentId, String password) async {
    final result =
        await _ref.read(apiClientProvider).login(studentId, password);
    switch (result) {
      case ApiOk(:final data):
        await _begin(studentId, data.token);
        state = AuthSignedIn(data.roll, needsBootstrap: true);
      case ApiUnavailable(:final message):
        // The saved password may be fine: keep it and let the user retry from
        // the prefilled login screen.
        state = AuthSignedOut(message: message);
      case _:
        await _savedPasswordRejected();
    }
  }

  /// Returns an error message on failure, or null on success. With [remember]
  /// the credentials are saved on this device for 30 days.
  Future<String?> login(String studentId, String password,
      {bool remember = false}) async {
    state = const AuthLoading();
    final result =
        await _ref.read(apiClientProvider).login(studentId, password);
    switch (result) {
      case ApiOk(:final data):
        await _begin(studentId, data.token);
        final credentials = _ref.read(credentialStoreProvider);
        await _quietly(() => remember
            ? credentials.save(studentId, password)
            : credentials.clear());
        state = AuthSignedIn(data.roll, needsBootstrap: true);
        return null;
      case ApiUnauthorized():
        state = const AuthSignedOut();
        return 'Invalid student ID or password.';
      case ApiUnavailable(:final message):
        state = const AuthSignedOut();
        return message;
      case ApiSessionExpired():
        state = const AuthSignedOut();
        return 'Please try again.';
    }
  }

  /// Take over the app for [account]: nothing cached or in memory from another
  /// student survives this.
  Future<void> _begin(String account, String token) async {
    _ref.read(sessionEpochProvider.notifier).state++;
    await _quietly(() async {
      final replaced = await _ref.read(localCacheProvider).claim(account);
      if (replaced) await _clearReminders();
    });
    await _useToken(token, account);
    _renewedAt = null;
    _nextRenewal = null;
  }

  Future<void> _useToken(String token, String account) async {
    _ref.read(tokenProvider.notifier).state = token;
    _ref.read(sessionProvider.notifier).reset();
    await _quietly(() => _ref.read(tokenStorageProvider).save(token, account));
  }

  /// Get a new token with the saved credentials after the session died, if the
  /// user opted into saving them. All callers share one login, at most one is
  /// made per expiry, and failures back off, so this can never loop.
  Future<SessionRenewal> renewSession() =>
      _renewal ??= _renew().whenComplete(() => _renewal = null);

  Future<SessionRenewal> _renew() async {
    if (state is! AuthSignedIn) return SessionRenewal.impossible;
    final epoch = _ref.read(sessionEpochProvider);
    bool stale() => !mounted || _ref.read(sessionEpochProvider) != epoch;

    final saved = await _ref.read(credentialStoreProvider).read();
    if (saved == null || stale()) return SessionRenewal.impossible;

    final now = DateTime.now();
    final renewedAt = _renewedAt;
    if (renewedAt != null && now.difference(renewedAt) < _minSessionLife) {
      return SessionRenewal.impossible;
    }
    final next = _nextRenewal;
    if (next != null && now.isBefore(next)) return SessionRenewal.unavailable;

    final result =
        await _ref.read(apiClientProvider).login(saved.id, saved.password);
    if (stale()) {
      if (result case ApiOk(:final data)) {
        unawaited(_ref.read(apiClientProvider).logout(data.token));
      }
      return SessionRenewal.impossible;
    }
    switch (result) {
      case ApiOk(:final data):
        _renewedAt = DateTime.now();
        _nextRenewal = null;
        await _useToken(data.token, saved.id);
        if (stale()) {
          // Logged out while saving it: the write may have landed after the wipe.
          if (_ref.read(tokenProvider) == null) {
            await _quietly(() => _ref.read(tokenStorageProvider).clear());
          }
          return SessionRenewal.impossible;
        }
        return SessionRenewal.renewed;
      case ApiUnavailable(:final retryAfter):
        _nextRenewal = DateTime.now().add(retryAfter ?? _retryDelay);
        return SessionRenewal.unavailable;
      case _:
        await _savedPasswordRejected();
        return SessionRenewal.impossible;
    }
  }

  Future<void> _savedPasswordRejected() => _signOut(
      message: 'Your saved password no longer works. Please sign in.',
      forget: true);

  /// The user's own "Log out": forgets everything about them on this device.
  Future<void> logout({String? message}) async {
    await _signOut(message: message, forget: true);
    await _quietly(_clearReminders);
  }

  Future<void> _clearReminders() =>
      _ref.read(calendarRemindersProvider.notifier).clear();

  /// The server no longer knows our session and it couldn't be renewed.
  Future<void> sessionEnded() => _signOut(message: _endedMessage);

  /// The "Log in again" action of the session-expired overlay. Renews in place
  /// when possible, otherwise goes to the login screen.
  Future<void> relogin() async {
    _renewedAt = null;
    switch (await renewSession()) {
      case SessionRenewal.renewed:
        // Resources that failed with the old session reload themselves.
        break;
      case SessionRenewal.unavailable || SessionRenewal.impossible:
        await sessionEnded();
    }
  }

  /// Signs out locally first, so it is instant and works offline; the server is
  /// told in the background. Concurrent calls share one run.
  ///
  /// With [forget] everything about the student is wiped. Otherwise someone who
  /// chose to be remembered keeps the saved login and the data behind it, so a
  /// request to forget is carried out even during or after such a sign-out.
  Future<void> _signOut({String? message, bool forget = false}) {
    final running = _signingOut;
    if (running != null) {
      return forget && !_forgetting
          ? running.then((_) => _signOut(message: message, forget: true))
          : running;
    }
    if (state is AuthSignedOut && !forget) return Future.value();
    _forgetting = forget;
    return _signingOut =
        _doSignOut(message, forget).whenComplete(() => _signingOut = null);
  }

  Future<void> _doSignOut(String? message, bool forget) async {
    // Before any await: from here on no request may use the token, and replies
    // still in flight are ignored.
    final token = _ref.read(tokenProvider);
    _ref.read(tokenProvider.notifier).state = null;
    _ref.read(sessionEpochProvider.notifier).state++;
    if (token != null && token.isNotEmpty) {
      unawaited(_ref.read(apiClientProvider).logout(token));
    }

    final keep =
        !forget && await _ref.read(credentialStoreProvider).read() != null;
    if (keep) {
      await _quietly(() => _ref.read(tokenStorageProvider).clear());
    } else {
      await _forgetSecrets();
      await _quietly(() => _ref.read(localCacheProvider).clearStudentData());
    }
    _ref.read(sessionProvider.notifier).reset();
    state = AuthSignedOut(message: message);
  }

  Future<void> _forgetSecrets() async {
    await _quietly(() => _ref.read(tokenStorageProvider).clear());
    await _quietly(() => _ref.read(credentialStoreProvider).clear());
  }

  /// Storage can fail (private browsing, a locked keystore). That must neither
  /// block signing in nor leave a sign-out half done.
  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }
}
