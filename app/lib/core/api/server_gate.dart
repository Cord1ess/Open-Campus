/// What one ping of the server found.
enum Ping { awake, asleep, unreachable }

/// Keeps requests back while the server is asleep.
///
/// The server keeps itself awake, but the free host may still stop it. It takes about
/// 20 seconds to wake. The host may also refuse every request for the server, whoever
/// it is from, and then only lets one through after about a minute without any: asking
/// every few seconds keeps it locked out. So after a quiet spell a single ping wakes
/// it, the next ones are far apart, and everything else waits for that.
class ServerGate {
  ServerGate(this._ping, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final Future<Ping> Function() _ping;
  final DateTime Function() _now;

  /// Pings in a row that find no server at all before giving up.
  static const _unreachableTries = 2;

  /// Well under the 15 minutes, since another clock counts them.
  static const _staysAwake = Duration(minutes: 10);

  /// A ping can hang for a minute by itself.
  static const _limit = Duration(minutes: 5);

  /// Seconds after each ping. The first ones are for a restart, which is short.
  static const _pauses = [3, 15, 65, 70, 75, 0];

  DateTime? _heardAt;
  Future<Ping>? _waking;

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
      return Ping.asleep;
    });
  }

  Future<Ping> _wake(bool Function() isOver) async {
    var unreachable = 0;
    for (final pause in _pauses) {
      final found = await _ping();
      if (found == Ping.awake) {
        heard();
        return found;
      }
      unreachable = found == Ping.unreachable ? unreachable + 1 : 0;
      if (unreachable == _unreachableTries) return found;
      if (isOver()) break;
      await Future<void>.delayed(Duration(seconds: pause));
    }
    return Ping.asleep;
  }
}
