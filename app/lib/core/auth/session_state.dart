import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the backend still has a live UCAM session for us.
///
/// Flipped to [expired] when any request gets a confirmed 409 that couldn't be
/// renewed, so the whole app reacts at once (a blocking re-login overlay).
enum SessionStatus { active, expired }

class SessionController extends StateNotifier<SessionStatus> {
  SessionController() : super(SessionStatus.active);

  /// Idempotent — safe to call from many requests at once.
  void markExpired() {
    if (state != SessionStatus.expired) state = SessionStatus.expired;
  }

  void reset() {
    if (state != SessionStatus.active) state = SessionStatus.active;
  }
}

final sessionProvider =
    StateNotifierProvider<SessionController, SessionStatus>((ref) {
  return SessionController();
});

/// Bumped every time the app changes hands (sign-out, new login). Every
/// provider holding student data watches it, so nothing of one student is left
/// in memory for the next, and requests still in flight are ignored.
final sessionEpochProvider = StateProvider<int>((_) => 0);
