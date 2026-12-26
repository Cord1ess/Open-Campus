/// What one ping of the server found.
enum Ping {
  awake,

  /// The host answered in its place, as it does while the server is asleep.
  refused,

  /// No answer in time.
  silent,

  /// There was no connection.
  unreachable
}

/// Keeps requests back while the server is asleep.
///
/// The server keeps itself awake, but the free host may still stop it. It takes about
/// 20 seconds to wake. The host may also refuse every request for the server, whoever
/// it is from, and then only lets one through after about a minute without any: asking
/// every few seconds keeps it locked out. So after a quiet spell a single ping wakes
/// it, the next ones are far apart, and everything else waits for that. A connection
/// that dropped for a moment is none of this and is tried again right away.
class ServerGate {
  ServerGate(this._ping, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final Future<Ping> Function() _ping;
  final DateTime Function() _now;

  /// Well under the 15 minutes, since another clock counts them.
  static const _staysAwake = Duration(minutes: 10);

  static const _limit = Duration(minutes: 5);

  /// Seconds after the first, second, ... ping that ended this way; the last one gives
  /// up. The first refusals may be from a restart, which is short.
  static const _pauses = {
    Ping.refused: [3, 15, 65, 70, 75, 0],
    Ping.silent: [3, 3, 3, 0],
    Ping.unreachable: [3, 3, 0],
  };

  DateTime? _heardAt;
  Future<Ping>? _waking;

  /// Whether requests are being kept back right now.
  bool get isWaiting => _waking != null;

  /// The server just answered.
  void heard() => _heardAt = _now();

  /// It seems to have fallen asleep after all.
  void lost() => _heardAt = null;

  /// Completes with [Ping.awake] once the server is, or with what kept it from that.
  Future<Ping> pass() async {
    final heardAt = _heardAt;
    if (heardAt != null && _now().difference(heardAt) < _staysAwake) {
      return Ping.awake;
    }
    return _waking ??= _wakeInTime().whenComplete(() => _waking = null);
  }

  Future<Ping> _wakeInTime() {
    var over = false;
    return _wake(() => over).timeout(_limit, onTimeout: () {
      over = true;
      return Ping.silent;
    });
  }

  Future<Ping> _wake(bool Function() isOver) async {
    final counts = <Ping, int>{};
    while (true) {
      final found = await _ping();
      if (found == Ping.awake) {
        heard();
        return found;
      }
      final pauses = _pauses[found]!;
      final count = counts[found] = (counts[found] ?? 0) + 1;
      if (count == pauses.length || isOver()) return found;
      await Future<void>.delayed(Duration(seconds: pauses[count - 1]));
      if (isOver()) return found;
    }
  }
}
