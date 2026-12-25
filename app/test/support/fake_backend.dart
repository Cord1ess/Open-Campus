import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:open_campus/core/api/api_client.dart';
import 'package:open_campus/core/auth/session_state.dart';
import 'package:open_campus/core/providers.dart';
import 'package:open_campus/features/auth/auth_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Reply = (int status, Object? body);

/// An in-memory backend. By default logins succeed with a token named after the
/// student ("token-A-1", "token-A-2", ...), every token stays valid, and any GET
/// returns `{"name": <student>}`. Pings are answered, but not listed.
class FakeBackend implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  /// Answers a request, or returns null to get the default reply.
  FutureOr<Reply?> Function(RequestOptions request)? onRequest;

  Set<String> deadTokens = {};
  int _logins = 0;

  int count(String path) => requests.where((r) => r.path == path).length;
  int get logins => count('/auth/login');

  static String? tokenOf(RequestOptions r) =>
      (r.headers['Authorization'] as String?)?.replaceFirst('Bearer ', '');

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.path == '/health') return _reply(200, {'status': 'ok'});
    requests.add(options);
    final (status, body) =
        await onRequest?.call(options) ?? _defaultReply(options);
    return _reply(status, body);
  }

  static ResponseBody _reply(int status, Object? body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  Reply _defaultReply(RequestOptions r) {
    if (r.path == '/auth/login') {
      final id = (r.data as Map)['student_id'] as String;
      return (200, {'token': 'token-$id-${++_logins}', 'roll': id});
    }
    if (!r.path.startsWith('/student')) return (200, <String, dynamic>{});
    final token = tokenOf(r);
    if (token == null || deadTokens.contains(token)) {
      return (401, {'detail': 'Invalid token'});
    }
    return (200, {'name': token.split('-')[1]});
  }

  @override
  void close({bool force = false}) {}
}

/// The real providers on top of [backend].
ProviderContainer container(FakeBackend backend,
        {List<Override> overrides = const []}) =>
    ProviderContainer(overrides: [
      apiClientProvider.overrideWith((ref) {
        AuthController auth() => ref.read(authControllerProvider.notifier);
        return ApiClient(
          tokenProvider: () => ref.read(tokenProvider),
          sessionId: () => ref.read(sessionEpochProvider),
          renewSession: () => auth().renewSession(),
          onSessionExpired: () =>
              ref.read(sessionProvider.notifier).markExpired(),
          onUnauthorized: () => auth().sessionEnded(),
          adapter: backend,
        );
      }),
      ...overrides,
    ]);

Map<String, String> savedLogin(String id, {Duration? validFor}) => {
      'oc_saved_credentials': jsonEncode({
        'id': id,
        'pw': 'secret',
        'exp': DateTime.now()
            .add(validFor ?? const Duration(days: 5))
            .millisecondsSinceEpoch,
      }),
    };

/// Preferences holding a cached home page of [owner].
Map<String, Object> cachedHome(String owner,
        {Duration age = const Duration(hours: 5)}) =>
    {
      'oc_v2_owner': owner,
      'oc_v2_student_home': jsonEncode({
        'owner': owner,
        'fetched_at': DateTime.now().subtract(age).toIso8601String(),
        'data': {'name': 'Cached $owner'},
      }),
    };

void setStorage({
  Map<String, Object> prefs = const {},
  Map<String, String> secure = const {},
}) {
  SharedPreferences.setMockInitialValues({...prefs});
  FlutterSecureStorage.setMockInitialValues({...secure});
}

/// Lets pending futures finish (real time; not for testWidgets).
Future<void> settle([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));
