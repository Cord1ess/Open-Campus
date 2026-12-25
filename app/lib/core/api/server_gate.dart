/// What one ping of the server found.
enum Ping { awake, asleep, unreachable }

/// Keeps requests back while the server is asleep.
///
/// The free host puts it to sleep after 15 quiet minutes. It takes about 20 seconds
/// to wake, and requests that arrive meanwhile may be refused, the more the longer. So
/// after a quiet spell a single ping wakes it, and everything else waits for that.
class ServerGate {
  ServerGate(this._ping,
      {required this.unreachableTries, DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final Future<Ping> Function() _ping;
  final DateTime Function() _now;

  /// Pings in a row that find no server at all before giving up.
  final int unreachableTries;

  /// Well under the 15 minutes, since another clock counts them.
  static const _staysAwake = Duration(minutes: 10);

  /// Longer than waking ever takes. A ping can hang for a minute by itself.
  static const _limit = Duration(seconds: 90);

  /// Seconds between pings: about a minute in all.
  static const _pauses = [1, 2, 4, 8, 8, 8, 8, 8, 8, 8];

  DateTime? _heardAt;
  Future<bool>? _waking;

  /// The server just answered.
  void heard() => _heardAt = _now();

  /// It seems to have fallen asleep after all.
  void lost() => _heardAt = null;

  /// Completes once the server is awake; false if it couldn't be reached.
  Future<bool> pass() async {
    final heardAt = _heardAt;
    if (heardAt != null && _now().difference(heardAt) < _staysAwake) {
      return true;
    }
    return _waking ??= _wakeInTime().whenComplete(() => _waking = null);
  }

  Future<bool> _wakeInTime() {
    var over = false;
    return _wake(() => over).timeout(_limit, onTimeout: () {
      over = true;
      return false;
    });
  }

  Future<bool> _wake(bool Function() isOver) async {
    var unreachable = 0;
    for (final pause in _pauses) {
      final found = await _ping();
      if (found == Ping.awake) {
        heard();
        return true;
      }
      unreachable = found == Ping.unreachable ? unreachable + 1 : 0;
      if (unreachable == unreachableTries || isOver()) return false;
      await Future<void>.delayed(Duration(seconds: pause));
    }
    return false;
  }
}
