import 'package:dio/dio.dart';

/// The browser manages its own connections.
HttpClientAdapter platformAdapter() => HttpClientAdapter();

bool isDeadConnection(Object? error) => false;
