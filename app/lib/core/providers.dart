import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_controller.dart';
import 'api/api_client.dart';
import 'auth/credential_store.dart';
import 'auth/session_state.dart';
import 'auth/token_storage.dart';
import 'cache/local_cache.dart';

final tokenStorageProvider = Provider((_) => TokenStorage());

/// Whether the UCAM password may be saved on this device (the "remember me"
/// option). Not in a browser: its key would sit in localStorage next to the
/// password, readable by every page served from the same origin.
final canSavePasswordProvider = Provider((_) => !kIsWeb);

final credentialStoreProvider = Provider(
    (ref) => CredentialStore(enabled: ref.watch(canSavePasswordProvider)));

final localCacheProvider = Provider((_) => LocalCache());

/// The current token, in memory. Set by the auth controller, which also keeps
/// it in secure storage.
final tokenProvider = StateProvider<String?>((_) => null);

final apiClientProvider = Provider((ref) {
  // Looked up on use, not here: the auth controller itself needs the client.
  AuthController auth() => ref.read(authControllerProvider.notifier);
  return ApiClient(
    tokenProvider: () => ref.read(tokenProvider),
    sessionId: () => ref.read(sessionEpochProvider),
    renewSession: () => auth().renewSession(),
    onSessionExpired: () => ref.read(sessionProvider.notifier).markExpired(),
    onUnauthorized: () => auth().sessionEnded(),
  );
});
