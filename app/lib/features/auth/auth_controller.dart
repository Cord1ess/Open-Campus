import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session_state.dart';
import '../../core/providers.dart';
import '../academics/calendar_reminders.dart';
import '../dashboard/dashboard_controller.dart';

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

  const AuthSignedIn(this.roll);
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(ref)..restore();
});

/// Signing in and out. The password is only ever passed on to the server, never
/// kept: once the session ends, the student types it again.
class AuthController extends StateNotifier<AuthState> {
  AuthController(this._ref) : super(const AuthLoading());
  final Ref _ref;

  static const _endedMessage = 'Your session ended. Please log in again.';
  static const _idleMessage =
      'You were logged out because nobody used the app for a while.';

  Future<void>? _signingOut;

  /// Restore the session on app start. Never throws: a storage failure lands
  /// the user on the login screen.
  ///
  /// A stored token is used as it is. The server forgets it after about an hour;
  /// the first request then ends the session.
  Future<void> restore() async {
    final storage = _ref.read(tokenStorageProvider);
    unawaited(_quietly(storage.deleteSavedPassword));
    unawaited(_quietly(CalendarReminders.forgetShared));
    try {
      final cache = _ref.read(localCacheProvider);
      final stored = await _storedToken();
      if (stored == null) {
        // Nobody is signed in, so nothing of theirs stays behind either.
        await cache.clearStudentData(keepOwner: true);
        state = const AuthSignedOut();
        return;
      }
      final account = stored.account;
      if (account != null) await cache.resume(account);
      _ref.read(tokenProvider.notifier).state = stored.token;
      state = AuthSignedIn(account ?? '');
    } catch (_) {
      state = const AuthSignedOut();
    }
  }

  /// An unreadable token is as good as none.
  Future<({String token, String? account})?> _storedToken() async {
    try {
      return await _ref.read(tokenStorageProvider).read();
    } catch (_) {
      return null;
    }
  }

  /// Returns an error message on failure, or null on success.
  Future<String?> login(String studentId, String password) async {
    state = const AuthLoading();
    final result =
        await _ref.read(apiClientProvider).login(studentId, password);
    if (result case ApiOk(:final data)) {
      await _begin(studentId, data);
      state = AuthSignedIn(data.roll);
      return null;
    }
    state = const AuthSignedOut();
    return switch (result) {
      ApiUnauthorized() => 'Invalid student ID or password.',
      ApiUnavailable(:final message) => message,
      _ => 'Please try again.',
    };
  }

  /// Take over the app for [account]: nothing cached or in memory from another
  /// student survives this.
  Future<void> _begin(String account, Login login) async {
    _ref.read(sessionEpochProvider.notifier).state++;
    await _quietly(() async {
      final replaced = await _ref.read(localCacheProvider).claim(account);
      if (replaced) await _clearReminders();
    });
    _ref.read(tokenProvider.notifier).state = login.token;
    _ref.read(sessionProvider.notifier).reset();
    await _quietly(
        () => _ref.read(tokenStorageProvider).save(login.token, account));
    if (login.home case final home?) {
      _ref.read(homeProvider.notifier).seed(home);
    }
  }

  /// The user's own "Log out".
  Future<void> logout() => _leave();

  /// Signs out and removes every trace of the student, their ID and calendar reminders
  /// included.
  Future<void> _leave({String? message}) async {
    await _signOut(message: message);
    await _quietly(_ref.read(localCacheProvider).clearStudentData);
    await _quietly(_clearReminders);
  }

  Future<void> _clearReminders() =>
      _ref.read(calendarRemindersProvider.notifier).clear();

  /// The server no longer knows our session, or UCAM ended it. On a phone the calendar
  /// reminders stay for when the same student comes back, see [_begin].
  Future<void> sessionEnded() => _ref.read(sharedDeviceProvider)
      ? _leave(message: _endedMessage)
      : _signOut(message: _endedMessage);

  /// Nobody has used the app for a while, see [idleSignOutProvider].
  Future<void> leftAlone() => _leave(message: _idleMessage);

  /// Signs out locally first, so it is instant and works offline; the server is
  /// told in the background. The student's data is wiped from this device.
  /// Concurrent calls share one run.
  Future<void> _signOut({String? message}) {
    if (_signingOut case final running?) return running;
    if (state is AuthSignedOut) return Future.value();
    return _signingOut =
        _doSignOut(message).whenComplete(() => _signingOut = null);
  }

  Future<void> _doSignOut(String? message) async {
    // Before any await: from here on no request may use the token, and replies
    // still in flight are ignored.
    final token = _ref.read(tokenProvider);
    _ref.read(tokenProvider.notifier).state = null;
    _ref.read(sessionEpochProvider.notifier).state++;
    if (token != null && token.isNotEmpty) {
      unawaited(_ref.read(apiClientProvider).logout(token));
    }
    await _quietly(() => _ref.read(tokenStorageProvider).clear());
    await _quietly(
        () => _ref.read(localCacheProvider).clearStudentData(keepOwner: true));
    _ref.read(sessionProvider.notifier).reset();
    state = AuthSignedOut(message: message);
  }

  /// Storage can fail (private browsing, a locked keystore). That must neither
  /// block signing in nor leave a sign-out half done.
  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }
}
