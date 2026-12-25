import 'package:dio/dio.dart';

import 'api_config.dart';

/// Result of a data call, distinguishing the states the UI cares about.
sealed class ApiResult<T> {
  const ApiResult();

  /// The data, or throws an [ApiException] carrying a user-readable message.
  T get orThrow => switch (this) {
        ApiOk<T>(:final data) => data,
        ApiUnauthorized<T>() =>
          throw const ApiException('Session ended. Please log in again.'),
        ApiSessionExpired<T>() =>
          throw const ApiException('Your UCAM session expired.'),
        ApiUnavailable<T>(:final message) => throw ApiException(message),
      };
}

class ApiOk<T> extends ApiResult<T> {
  final T data;
  const ApiOk(this.data);
}

/// 401 — our token is invalid/expired. Hard re-login.
class ApiUnauthorized<T> extends ApiResult<T> {
  const ApiUnauthorized();
}

/// 409 — the UCAM session expired upstream. Soft re-login prompt; the app can
/// keep showing its on-device copy.
class ApiSessionExpired<T> extends ApiResult<T> {
  const ApiSessionExpired();
}

/// Network, portal or server trouble. Show the on-device copy if there is one.
class ApiUnavailable<T> extends ApiResult<T> {
  final String message;

  /// Whether trying again right away has a real chance (a dropped connection or
  /// a gateway error, as opposed to e.g. a rate limit or an unreadable reply).
  final bool retryable;

  /// Set when the server asked us to slow down.
  final Duration? retryAfter;

  const ApiUnavailable(this.message, {this.retryable = false, this.retryAfter});
}

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  @override
  String toString() => message;
}

/// Outcome of asking the auth layer for a new session after the old one died.
enum SessionRenewal {
  /// A new token is in place; the request can be sent again.
  renewed,

  /// It should be possible, but the server can't be reached right now.
  unavailable,

  /// There is nothing to renew with; the user has to log in.
  impossible,
}

/// Liveness of the backend, as reported by [ApiClient.healthCheck].
enum ServerState { online, waking, offline }

class ServerStatus {
  final ServerState state;
  final int? latencyMs;
  const ServerStatus(this.state, {this.latencyMs});
}

/// Thin wrapper over dio. Adds the bearer token, renews a dead session once per
/// request, and maps responses to [ApiResult] so screens never see raw HTTP.
class ApiClient {
  ApiClient({
    String? Function()? tokenProvider,
    int Function()? sessionId,
    Future<SessionRenewal> Function()? renewSession,
    void Function()? onSessionExpired,
    void Function()? onUnauthorized,
    // Injectable transport for tests. Null in production.
    HttpClientAdapter? adapter,
  })  : _token = tokenProvider ?? _noToken,
        _sessionId = sessionId ?? _singleSession,
        _renewSession = renewSession ?? _cannotRenew,
        _onSessionExpired = onSessionExpired,
        _onUnauthorized = onUnauthorized,
        _dio = Dio(BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          // A sleeping free-tier backend takes 30-50s to wake, so a cold start
          // must fit in the timeout.
          connectTimeout: _coldStartBudget,
          receiveTimeout: _coldStartBudget,
          // Non-2xx is handled here rather than thrown.
          validateStatus: (_) => true,
        )) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  static const _coldStartBudget = Duration(seconds: 60);

  static String? _noToken() => null;
  static int _singleSession() => 0;
  static Future<SessionRenewal> _cannotRenew() async =>
      SessionRenewal.impossible;

  final Dio _dio;
  final String? Function() _token;

  /// Changes whenever the signed-in session changes hands (logout, new login).
  /// A response that arrives under a different id than it was requested under is
  /// dropped, so one student's late reply can't sign out the next one.
  final int Function() _sessionId;
  final Future<SessionRenewal> Function() _renewSession;
  final void Function()? _onSessionExpired;
  final void Function()? _onUnauthorized;

  static Options _bearer(String? token, {ResponseType? responseType}) =>
      Options(
        responseType: responseType,
        headers: {
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        },
      );

  /// Fire-and-forget ping so a sleeping backend starts waking while the user is
  /// still typing credentials.
  Future<void> warmUp() async {
    try {
      await _dio.get('/health');
    } catch (_) {/* best effort */}
  }

  /// Runs [request] again once if the first attempt failed the way a waking
  /// server does (it often drops the first connection).
  static Future<T> _withColdStartRetry<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (e) {
      if (!_isColdStart(e)) rethrow;
      return request();
    }
  }

  static bool _isColdStart(DioException e) => switch (e.type) {
        DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout =>
          true,
        _ => false,
      };

  /// Pings /health and reports the server status with round-trip latency.
  Future<ServerStatus> healthCheck() async {
    final sw = Stopwatch();
    try {
      final r = await _withColdStartRetry(() {
        sw
          ..reset()
          ..start();
        return _dio.get('/health');
      });
      final ms = sw.elapsedMilliseconds;
      // A slow answer usually means it was asleep.
      final waking = r.statusCode == 200 && ms > 3000;
      return ServerStatus(waking ? ServerState.waking : ServerState.online,
          latencyMs: ms);
    } on DioException catch (e) {
      return ServerStatus(
          _isColdStart(e) ? ServerState.waking : ServerState.offline);
    } catch (_) {
      return const ServerStatus(ServerState.offline);
    }
  }

  /// POST /auth/login — returns the token on success.
  Future<ApiResult<({String token, String roll})>> login(
      String studentId, String password) async {
    try {
      final r = await _withColdStartRetry(() => _dio.post('/auth/login',
          data: {'student_id': studentId, 'password': password}));
      if (r.statusCode == 401) return const ApiUnauthorized();
      if (r.statusCode != 200) {
        return _unavailable(r, fallback: 'Login failed.');
      }
      final d = r.data;
      if (d is Map && d['token'] is String && d['roll'] is String) {
        return ApiOk((token: d['token'] as String, roll: d['roll'] as String));
      }
      return const ApiUnavailable('Unexpected response from the server.');
    } on DioException catch (e) {
      return _networkFailure(e);
    }
  }

  /// Ends the server-side session of [token]. The token is passed in because by
  /// now the app has already forgotten it.
  Future<void> logout(String token) async {
    try {
      await _dio
          .post('/auth/logout', options: _bearer(token))
          .timeout(const Duration(seconds: 10));
    } catch (_) {/* best effort; the server expires it anyway */}
  }

  /// GET returning parsed JSON. [auth] is false for public endpoints, which then
  /// never wait for (or affect) the student's session.
  Future<ApiResult<T>> getJson<T>(String path, T Function(dynamic json) parse,
      {bool auth = true}) async {
    final result = await _get<dynamic>(path, auth: auth);
    if (result case ApiOk(:final data)) {
      try {
        return ApiOk(parse(data));
      } catch (_) {
        return const ApiUnavailable(
            'The server sent a reply the app couldn’t read.');
      }
    }
    return _recast(result);
  }

  /// Authenticated GET returning raw bytes (the avatar proxy). Null when there
  /// is no image, so callers can fall back to a placeholder.
  Future<List<int>?> getBytes(String path) async {
    final result =
        await _get<List<int>>(path, responseType: ResponseType.bytes);
    return switch (result) {
      ApiOk(:final data) when data != null && data.isNotEmpty => data,
      _ => null,
    };
  }

  static ApiResult<T> _recast<T>(ApiResult<Object?> r) => switch (r) {
        ApiOk() => throw StateError('only failures can be recast'),
        ApiUnauthorized() => ApiUnauthorized<T>(),
        ApiSessionExpired() => ApiSessionExpired<T>(),
        ApiUnavailable(:final message, :final retryable, :final retryAfter) =>
          ApiUnavailable<T>(message,
              retryable: retryable, retryAfter: retryAfter),
      };

  Future<ApiResult<D?>> _get<D>(String path,
      {bool auth = true, ResponseType? responseType}) async {
    final session = _sessionId();
    bool handedOver() => auth && _sessionId() != session;
    var confirmed409 = false;
    var renewed = false;

    try {
      while (true) {
        final token = auth ? _token() : null;
        final signedOut = auth && (token == null || token.isEmpty);

        // Without a token (the saved login is still running in the background)
        // go straight to waiting for one.
        final r = signedOut
            ? null
            : await _dio.get<D>(path,
                options: _bearer(token, responseType: responseType));
        if (handedOver()) return const ApiUnauthorized();

        final code = r?.statusCode ?? 401;
        if (code == 200) return ApiOk(r!.data);
        if (!auth || (code != 401 && code != 409)) return _unavailable(r!);

        // UCAM sometimes serves its login page for a moment on a live session,
        // so a 409 only counts when it happens twice.
        if (code == 409 && !confirmed409) {
          confirmed409 = true;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          if (handedOver()) return const ApiUnauthorized();
          continue;
        }

        if (!renewed) {
          renewed = true;
          // Another request may have renewed the session while this one was out.
          final outcome = !signedOut && _token() != token
              ? SessionRenewal.renewed
              : await _renewSession();
          if (handedOver()) return const ApiUnauthorized();
          if (outcome == SessionRenewal.renewed) {
            confirmed409 = false;
            continue;
          }
          if (outcome == SessionRenewal.unavailable) {
            return const ApiUnavailable(
                'Couldn’t sign in again. The server may be waking up.');
          }
        }

        if (code == 409) {
          _onSessionExpired?.call();
          return const ApiSessionExpired();
        }
        _onUnauthorized?.call();
        return const ApiUnauthorized();
      }
    } on DioException catch (e) {
      return _networkFailure(e);
    } catch (_) {
      return const ApiUnavailable('Something went wrong. Please try again.');
    }
  }

  static ApiUnavailable<T> _unavailable<T>(Response<dynamic> r,
      {String fallback = 'Service unavailable.'}) {
    final d = r.data;
    final code = r.statusCode;
    return ApiUnavailable(
      d is Map && d['detail'] is String ? d['detail'] as String : fallback,
      retryable: code == 502 || code == 503 || code == 504,
      retryAfter: code == 429
          // Browsers hide the header from cross-origin scripts.
          ? Duration(
              seconds:
                  int.tryParse(r.headers.value('retry-after') ?? '') ?? 120)
          : null,
    );
  }

  static ApiUnavailable<T> _networkFailure<T>(DioException e) =>
      switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout =>
          const ApiUnavailable(
              'The server is waking up — this can take up to a minute on the '
              'free tier. Please try again in a moment.'),
        DioExceptionType.connectionError => const ApiUnavailable(
            'Cannot reach the Open Campus server. Check your connection and '
            'try again.',
            retryable: true),
        _ => const ApiUnavailable('Network error. Please try again.'),
      };
}
