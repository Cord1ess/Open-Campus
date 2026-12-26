import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/core/api/api_client.dart';
import 'package:open_campus/core/api/server_gate.dart';

/// A host whose server is asleep: it answers for the server, in plain text, until
/// [wake]. A null status is a dropped connection.
class _SleepyHost implements HttpClientAdapter {
  _SleepyHost(this.asleep, {this.websiteUp = false});

  /// Whether the website, which is on another host, can be reached.
  bool websiteUp;
  List<int?> asleep;
  final log = <String>[];

  /// The next request goes out on a connection that is closed by now.
  bool dead = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    log.add(options.path);
    if (options.path.endsWith('version.json') && websiteUp) {
      return ResponseBody.fromString('{}', 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
    }
    if (dead) {
      dead = false;
      throw const HttpException('Connection closed before full header was '
          'received');
    }
    if (asleep.isEmpty) {
      return ResponseBody.fromString(
          jsonEncode({'token': 't', 'roll': 'r'}), 200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          });
    }
    final status = asleep.removeAt(0);
    if (status == null) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'refused');
    }
    return ResponseBody.fromString('Too many requests', status, headers: {
      Headers.contentTypeHeader: ['text/plain'],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Runs [body] with a clock that jumps ahead, so nothing really waits.
void _test(String name, Future<void> Function() body) =>
    testWidgets(name, (t) async {
      var done = false;
      Object? failure;
      unawaited(body().catchError((Object e) {
        failure = e;
      }).whenComplete(() => done = true));
      for (var i = 0; i < 600 && !done; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      if (failure != null) throw failure!;
      expect(done, isTrue);
      await t.pumpWidget(const SizedBox());
    });

void main() {
  group('gate', () {
    late List<Ping> pings;
    late DateTime now;
    late ServerGate gate;
    var sent = 0;

    setUp(() {
      sent = 0;
      now = DateTime(2026);
      pings = [];
      gate = ServerGate(() async {
        sent++;
        return pings.isEmpty ? Ping.awake : pings.removeAt(0);
      }, clock: () => now);
    });

    _test('one ping wakes the server for everyone', () async {
      pings = [Ping.refused, Ping.silent];
      final passed =
          await Future.wait([for (var i = 0; i < 5; i++) gate.pass()]);
      expectSync(passed, everyElement(Ping.awake));
      expectSync(sent, 3);
      await gate.pass();
      expectSync(sent, 3);
    });

    _test('it is asked again after ten quiet minutes, or when lost', () async {
      await gate.pass();
      now = now.add(const Duration(minutes: 9));
      gate.heard();
      now = now.add(const Duration(minutes: 9));
      await gate.pass();
      expectSync(sent, 1);
      now = now.add(const Duration(minutes: 1));
      await gate.pass();
      expectSync(sent, 2);
      gate.lost();
      await gate.pass();
      expectSync(sent, 3);
    });

    _test('no server at all is reported soon, and tried anew next time',
        () async {
      pings = List.filled(3, Ping.unreachable, growable: true);
      expectSync(await gate.pass(), Ping.unreachable);
      expectSync(sent, 3);
      expectSync(await gate.pass(), Ping.awake);
    });

    _test('it gives up on a server that never wakes', () async {
      pings = List.filled(99, Ping.refused, growable: true);
      expectSync(await gate.pass(), Ping.refused);
      expectSync(sent, 6);
    });

    _test('a locked out server gets a minute of silence', () async {
      var clock = 0, last = 0;
      final timer = Timer.periodic(const Duration(seconds: 1), (_) => clock++);
      final strict = ServerGate(() async {
        final quiet = clock - last;
        last = clock;
        return quiet >= 60 ? Ping.awake : Ping.refused;
      });
      expectSync(await strict.pass(), Ping.awake);
      timer.cancel();
      expectSync(clock, lessThan(90));
    });

    _test('a connection that comes and goes costs seconds, not minutes',
        () async {
      var waited = 0;
      final clock = Timer.periodic(const Duration(seconds: 1), (_) => waited++);
      pings = [
        Ping.unreachable, Ping.refused, Ping.silent, Ping.unreachable,
        Ping.silent //
      ];
      expectSync(gate.isWaiting, isFalse);
      final passed = gate.pass();
      expectSync(gate.isWaiting, isTrue);
      expectSync(await passed, Ping.awake);
      expectSync(gate.isWaiting, isFalse);
      clock.cancel();
      expectSync(waited, lessThan(20));
    });

    _test('it gives up on a server that never answers', () async {
      var asked = 0;
      final hanging = ServerGate(() async {
        asked++;
        await Future<void>.delayed(const Duration(seconds: 100));
        return Ping.silent;
      });
      var waited = 0;
      final clock = Timer.periodic(const Duration(seconds: 1), (_) => waited++);
      expectSync(await hanging.pass(), Ping.silent);
      clock.cancel();
      expectSync(waited, inInclusiveRange(299, 301));
      await Future<void>.delayed(const Duration(seconds: 200));
      expectSync(asked, lessThan(5), reason: 'and stops asking');
    });
  });

  group('client', () {
    test('a ping is not what ad blockers stop', () {
      expect(ApiClient.pingPath, isNot(contains('health')));
    });

    _test('requests wait while the host refuses, then go out once', () async {
      final host = _SleepyHost([429, 503, 502]);
      final api = ApiClient(adapter: host, tokenProvider: () => 't');
      final results = await Future.wait([
        for (final path in ['/a', '/b', '/c'])
          api.getJson<Object?>(path, (j) => j),
      ]);
      expectSync(results, everyElement(isA<ApiOk>()));
      expectSync(host.log,
          [for (var i = 0; i < 4; i++) ApiClient.pingPath, '/a', '/b', '/c']);
    });

    _test('a login refused by the host is neither lost nor a lockout',
        () async {
      final host = _SleepyHost([]);
      final api = ApiClient(adapter: host);
      await api.warmUp();
      host.asleep = [429]; // it fell asleep since
      expectSync(await api.login('A', 'pw'), isA<ApiOk<Login>>());
      expectSync(host.log, [
        ApiClient.pingPath,
        '/auth/login',
        ApiClient.pingPath,
        '/auth/login'
      ]);
    });

    _test('a kept connection that died is replaced', () async {
      final host = _SleepyHost([]);
      final api = ApiClient(adapter: host);
      await api.warmUp();
      host.dead = true;
      expectSync(await api.getJson<Object?>('/a', (j) => j, auth: false),
          isA<ApiOk>());
      expectSync(
          host.log, [ApiClient.pingPath, '/a', ApiClient.pingPath, '/a']);
    });

    _test('without a connection nothing but pings goes out', () async {
      final host = _SleepyHost([null, null, null]);
      final api = ApiClient(adapter: host);
      expectSync(
          await api.login('A', 'pw'),
          isA<ApiUnavailable<Login>>()
              .having((r) => r.message, 'message', contains('Cannot reach')));
      expectSync(host.log,
          [ApiClient.pingPath, ApiClient.pingPath, ApiClient.pingPath]);
    });

    _test('in a browser a refusal is not taken for a lost connection',
        () async {
      // It looks the same; only the app's own website still answers.
      final host =
          _SleepyHost(List.filled(3, null, growable: true), websiteUp: true);
      final api = ApiClient(adapter: host, inBrowser: true);
      expectSync(await api.login('A', 'pw'), isA<ApiOk<Login>>());
      expectSync(host.log.where((p) => p == ApiClient.pingPath), hasLength(4));

      host.asleep = List.filled(99, null, growable: true);
      final asleep = ApiClient(adapter: host, inBrowser: true);
      expectSync(
          await asleep.login('A', 'pw'),
          isA<ApiUnavailable<Login>>()
              .having((r) => r.message, 'message', contains('waking up')));

      host.websiteUp = false;
      final offline = ApiClient(adapter: host, inBrowser: true);
      expectSync(
          await offline.login('A', 'pw'),
          isA<ApiUnavailable<Login>>()
              .having((r) => r.message, 'message', contains('Cannot reach')));
    });
  });
}
