import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:saber/data/backup/remote_backup.dart';

/// Sends requests with timeouts and limited exponential backoff.
///
/// Its exceptions never contain URLs, headers or bodies, since those can hold
/// secrets.
class DriveHttp {
  new({
    http.Client? client,
    Future<void> Function(Duration duration)? sleep,
    Random? random,
  }) : _injectedClient = client,
       _sleep = sleep ?? Future<void>.delayed,
       _random = random ?? Random();

  static const maxRetries = 5;
  static const defaultTimeout = Duration(seconds: 60);

  final http.Client? _injectedClient;
  final Future<void> Function(Duration duration) _sleep;
  final Random _random;

  late final http.Client _client = _injectedClient ?? http.Client();

  /// Sends one request and returns the response as soon as its headers arrive.
  Future<http.StreamedResponse> open(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
    Duration timeout = defaultTimeout,
  }) {
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(method, uri, abortTrigger: abort.future)
          // Drive answers unfinished uploads with 308, which isn't a redirect.
          ..followRedirects = method == 'GET'
          ..headers.addAll(headers);
    if (body != null) request.bodyBytes = body;
    return _mapNetworkErrors(() async {
      try {
        return await _client.send(request).timeout(timeout);
      } on TimeoutException {
        abort.complete();
        rethrow;
      }
    });
  }

  /// Sends one request and reads the whole response.
  Future<http.Response> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
    Duration timeout = defaultTimeout,
  }) async {
    final response = await open(
      method,
      uri,
      headers: headers,
      body: body,
      timeout: timeout,
    );
    return _mapNetworkErrors(
      () => http.Response.fromStream(response).timeout(timeout),
    );
  }

  /// Like [send], but retries network errors and temporary server errors.
  Future<http.Response> sendRetrying(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    for (var failures = 0; ; failures++) {
      http.Response? response;
      try {
        response = await send(method, uri, headers: headers, body: body);
        if (!isTransient(response) || failures >= maxRetries) return response;
      } on RemoteBackupException catch (e) {
        if (e.kind != .network || failures >= maxRetries) rethrow;
      }
      await backOff(failures, response?.headers['retry-after']);
    }
  }

  /// Waits about 1, 2, 4, 8, 16 s, or longer if the server asks for it.
  Future<void> backOff(int failures, [String? retryAfter]) {
    final milliseconds = 1000 * (1 << min(failures, 4)) + _random.nextInt(1000);
    final requested = (int.tryParse(retryAfter ?? '') ?? 0).clamp(0, 60);
    return _sleep(Duration(milliseconds: max(milliseconds, requested * 1000)));
  }
}

Future<T> _mapNetworkErrors<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (e) {
    throw asNetworkError(e) ?? e;
  }
}

/// Returns null if [error] isn't a network error.
RemoteBackupException? asNetworkError(Object error) => switch (error) {
  http.ClientException() ||
  SocketException() ||
  TlsException() ||
  HttpException() ||
  TimeoutException() => .new(.network, '${error.runtimeType}'),
  _ => null,
};

const _rateLimitReasons = {'rateLimitExceeded', 'userRateLimitExceeded'};

/// Whether the same request may succeed later.
bool isTransient(http.Response response) => switch (response.statusCode) {
  408 || 429 || >= 500 => true,
  403 => _rateLimitReasons.contains(driveErrorReason(response)),
  _ => false,
};

/// The machine-readable reason in a Drive error response.
String? driveErrorReason(http.Response response) {
  final error = decodeJsonObject(response)?['error'];
  if (error is! Map) return null;
  final errors = error['errors'];
  final first = errors is List ? errors.firstOrNull : null;
  final reason = first is Map ? first['reason'] : error['status'];
  return reason is String ? reason : null;
}

RemoteBackupException driveException(http.Response response) {
  final reason = driveErrorReason(response);
  return .new(switch ((response.statusCode, reason)) {
    (_, 'storageQuotaExceeded') => .quotaExceeded,
    (401, _) => .signInNeeded,
    (403, 'insufficientPermissions' || 'insufficientScopes') => .signInNeeded,
    _ when isTransient(response) => .network,
    _ => .other,
  }, 'HTTP ${response.statusCode}${reason == null ? '' : ' $reason'}');
}

/// Returns null if the body isn't a JSON object.
Map<String, Object?>? decodeJsonObject(http.Response response) {
  try {
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    return json is Map<String, Object?> ? json : null;
  } on FormatException {
    return null;
  }
}
