import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_controller.dart';
import 'api/api_client.dart';
import 'auth/session_state.dart';
import 'auth/token_storage.dart';
import 'cache/local_cache.dart';

final tokenStorageProvider = Provider((_) => TokenStorage());

final localCacheProvider = Provider((_) => LocalCache());

/// Whether the next person can simply go on using the app. A browser may be on
/// anybody's computer; a phone has its own lock.
final sharedDeviceProvider = Provider((_) => kIsWeb);

/// The current token, in memory. Set by the auth controller, which also keeps
/// it in secure storage.
final tokenProvider = StateProvider<String?>((_) => null);

final apiClientProvider = Provider((ref) {
  // The auth controller is looked up on use: it needs the client itself.
  return ApiClient(
    tokenProvider: () => ref.read(tokenProvider),
    sessionId: () => ref.read(sessionEpochProvider),
    onSessionExpired: () => ref.read(sessionProvider.notifier).markExpired(),
    onUnauthorized: () =>
        ref.read(authControllerProvider.notifier).sessionEnded(),
  );
});
