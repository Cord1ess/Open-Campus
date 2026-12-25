import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Keeps connections open between taps. dio would close them after 3 seconds, and
/// a new one costs a phone several round trips.
HttpClientAdapter platformAdapter() => IOHttpClientAdapter(
    createHttpClient: () =>
        HttpClient()..idleTimeout = const Duration(seconds: 90));

/// Whether a request failed on a connection that was kept open and has died since,
/// which dio reports as an unknown error. A new one may well work.
bool isDeadConnection(Object? error) => error is IOException;
