import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_config.dart';
import 'http_adapter.dart';
import 'server_gate.dart';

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

/// Liveness of the backend, as reported by [ApiClient.healthCheck].
enum ServerState { online, waking, offline }

class ServerStatus {
  final ServerState state;
  final int? latencyMs;
  const ServerStatus(this.state, {this.latencyMs});
}

/// A successful login. [home] is the home page's data, if the server sent it.
typedef Login = ({String token, String roll, Map<String, dynamic>? home});

/// Thin wrapper over dio. Adds the bearer token and maps responses to [ApiResult]
/// so screens never see raw HTTP.
class ApiClient {
  ApiClient({
    String? Function()? tokenProvider,
    int Function()? sessionId,
    void Function()? onSessionExpired,
    void Function()? onUnauthorized,
    // Injectable transport for tests. Null in production.
    HttpClientAdapter? adapter,
    bool inBrowser = kIsWeb,
  })  : _inBrowser = inBrowser,
        _token = tokenProvider ?? _noToken,
        _sessionId = sessionId ?? _singleSession,
        _onSessionExpired = onSessionExpired,
        _onUnauthorized = onUnauthorized,
        _dio = Dio(BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          // UCAM can take most of this at busy times, and so does waking up.
          connectTimeout: _patience,
          receiveTimeout: _patience,
          // Non-2xx is handled here rather than thrown.
          validateStatus: (_) => true,
        )) {
    _dio.httpClientAdapter = adapter ?? platformAdapter();
  }

  static const _patience = Duration(seconds: 60);

  /// Waking takes the server about 20 seconds. A ping that takes longer than this is
  /// more likely stuck on a connection that has changed.
  static const _pingPatience = Duration(seconds: 30);

  /// What a ping asks for: small and public. Not /health: ad blockers stop that on
  /// every site hosted by Render (EasyPrivacy has the rule `||onrender.com/health`).
  static const pingPath = '/disclaimer';

  static String? _noToken() => null;
  static int _singleSession() => 0;

  final Dio _dio;

  final bool _inBrowser;
  late final _gate = ServerGate(_ping);

  final String? Function() _token;

  /// Changes whenever the signed-in session changes hands (logout, new login).
  /// A response that arrives under a different id than it was requested under is
  /// dropped, so one student's late reply can't sign out the next one.
  final int Function() _sessionId;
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

  /// Whether requests are waiting for the server to be reached or to wake up.
  bool get isWaitingForServer => _gate.isWaiting;

  /// Has a sleeping server wake up before it is needed.
  Future<void> warmUp() => _gate.pass();

  /// Someone is about to log in: lets the server fetch UCAM's login page already.
  Future<void> prepareLogin() async {
    try {
      await _send(() => _dio.post('/auth/prepare'));
    } catch (_) {/* best effort; the login works without it */}
  }

  Future<Ping> _ping() async {
    try {
      final r = await _dio.get<dynamic>(pingPath).timeout(_pingPatience);
      return _refusedByHost(r) ? Ping.refused : Ping.awake;
    } on TimeoutException {
      return Ping.silent;
    } on DioException catch (e) {
      if (_isTimeout(e)) return Ping.silent;
      return await _isOnline() ? Ping.refused : Ping.unreachable;
    }
  }

  /// A browser doesn't tell a refusal by the host from having no connection, but
  /// without one the app's own website can't be reached either.
  Future<bool> _isOnline() async {
    if (!_inBrowser) return false;
    try {
      final r = await _dio.get<dynamic>('${ApiConfig.siteUrl}version.json',
          queryParameters: {
            't': DateTime.now().millisecondsSinceEpoch
          }).timeout(const Duration(seconds: 10));
      return r.statusCode == 200;
    } on DioException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  /// Sends [request] once the server is awake, and once more if it turns out that
  /// it wasn't. Throws the [Ping] that found no server.
  Future<Response<T>> _send<T>(Future<Response<T>> Function() request) async {
    for (var last = false;; last = true) {
      final found = await _gate.pass();
      if (found != Ping.awake) throw found;
      try {
        final r = await request();
        if (!_refusedByHost(r)) {
          _gate.heard();
          return r;
        }
        _gate.lost();
        if (last) return r;
      } on DioException catch (e) {
        if (e.type != DioExceptionType.connectionError &&
            !isDeadConnection(e.error)) {
          rethrow;
        }
        _gate.lost();
        if (last) rethrow;
      }
    }
  }

  /// Whether the host answered in the server's place, as it does while that is
  /// asleep or restarting. The server's own errors are always JSON.
  static bool _refusedByHost(Response<dynamic> r) {
    final code = r.statusCode ?? 0;
    final type = r.headers.value(Headers.contentTypeHeader) ?? '';
    return (code == 429 || code > 500) &&
        !type.startsWith(Headers.jsonContentType);
  }

  static bool _isTimeout(DioException e) =>
      e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.receiveTimeout;

  /// Pings the server and reports its status with the round-trip latency.
  Future<ServerStatus> healthCheck() async {
    final sw = Stopwatch()..start();
    final found = await _ping();
    final ms = sw.elapsedMilliseconds;
    switch (found) {
      case Ping.awake:
        _gate.heard();
        // A slow answer usually means it was asleep.
        return ServerStatus(ms > 3000 ? ServerState.waking : ServerState.online,
            latencyMs: ms);
      case Ping.refused || Ping.silent:
        return const ServerStatus(ServerState.waking);
      case Ping.unreachable:
        return const ServerStatus(ServerState.offline);
    }
  }

  /// The answer includes the home page's data, and the server starts reading the
  /// rest of the dashboard.
  Future<ApiResult<Login>> login(String studentId, String password) async {
    try {
      final r = await _send(() => _dio.post('/auth/login', data: {
            'student_id': studentId,
            'password': password,
            'preload': true,
          }));
      if (r.statusCode == 401) return const ApiUnauthorized();
      if (r.statusCode != 200) {
        return _unavailable(r, fallback: 'Login failed.');
      }
      if (r.data
          case {'token': final String token, 'roll': final String roll}) {
        final home = (r.data as Map)['home'];
        return ApiOk((
          token: token,
          roll: roll,
          home: home is Map<String, dynamic> ? home : null
        ));
      }
      return const ApiUnavailable('Unexpected response from the server.');
    } catch (e) {
      return _failure(e);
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
    if (result case ApiOk(:final data)) return _parse(data, parse);
    return _recast(result);
  }

  /// GET of a public file on the app's own website, which never sleeps.
  Future<ApiResult<T>> getSiteJson<T>(
      String file, T Function(dynamic json) parse) async {
    try {
      final r = await _dio.get<dynamic>('${ApiConfig.siteUrl}$file');
      return r.statusCode == 200 ? _parse(r.data, parse) : _unavailable(r);
    } catch (e) {
      return _failure(e);
    }
  }

  static ApiResult<T> _parse<T>(dynamic data, T Function(dynamic) parse) {
    try {
      return ApiOk(parse(data));
    } catch (_) {
      return const ApiUnavailable(
          'The server sent a reply the app couldn’t read.');
    }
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
    final token = auth ? _token() : null;
    if (auth && (token == null || token.isEmpty)) {
      return const ApiUnauthorized();
    }
    final session = _sessionId();
    Future<Response<D>> send() => _send(() =>
        _dio.get<D>(path, options: _bearer(token, responseType: responseType)));

    try {
      var r = await send();
      if (auth && r.statusCode == 409 && _sessionId() == session) {
        // UCAM sometimes serves its login page for a moment on a live session,
        // so a 409 only counts when it happens twice.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (_sessionId() == session) r = await send();
      }
      if (auth && _sessionId() != session) return const ApiUnauthorized();
      switch (r.statusCode) {
        case 200:
          return ApiOk(r.data);
        case 401 when auth:
          _onUnauthorized?.call();
          return const ApiUnauthorized();
        case 409 when auth:
          _onSessionExpired?.call();
          return const ApiSessionExpired();
        default:
          return _unavailable(r);
      }
    } catch (e) {
      return _failure(e);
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

  static ApiUnavailable<T> _failure<T>(Object e) => switch (e) {
        DioException() when _isTimeout(e) => const ApiUnavailable(
            'The university portal is taking too long to answer. Please try '
            'again in a moment.'),
        Ping.refused ||
        Ping.silent =>
          const ApiUnavailable('The Open Campus server is still '
              'waking up. Please try again in a minute.'),
        Ping.unreachable ||
        DioException(type: DioExceptionType.connectionError) =>
          const ApiUnavailable('Cannot reach the Open Campus server. Check '
              'your connection and try again.'),
        DioException() =>
          const ApiUnavailable('Network error. Please try again.'),
        _ => const ApiUnavailable('Something went wrong. Please try again.'),
      };
}
