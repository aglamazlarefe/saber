import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';

/// Listens on 127.0.0.1 only and hands each request to [McpEndpoint].
class McpHttpServer {
  static final log = Logger('McpHttpServer');

  HttpServer? _server;
  var _inFlight = 0;

  bool get isRunning => _server != null;

  /// Throws if the port is in use or can't be bound.
  Future<void> start(int port, McpEndpoint endpoint) async {
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      port,
      shared: false,
    );
    server.idleTimeout = const Duration(seconds: 15);
    _server = server;
    server.listen(
      (request) => _handle(request, endpoint),
      onError: (Object e) => log.warning('Server error: ${e.runtimeType}'),
    );
    log.info('Listening on 127.0.0.1:$port');
  }

  Future<void> close() async {
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request, McpEndpoint endpoint) async {
    if (_inFlight >= McpLimits.maxConcurrentRequests) {
      request.response.statusCode = 503;
      request.response.persistentConnection = false;
      await request.response.close();
      return;
    }
    _inFlight++;
    try {
      final headers = <String, String>{};
      request.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(', ');
      });

      var body = '';
      var bodyTooLarge = false;
      if (request.method == 'POST') {
        final read = await _readBody(
          request,
        ).timeout(const Duration(seconds: 10), onTimeout: () => (null, true));
        body = read.$1 ?? '';
        bodyTooLarge = read.$2;
      }

      final response = await endpoint.handle(
        McpRequest(
          method: request.method,
          path: request.uri.path,
          headers: headers,
          body: body,
          bodyTooLarge: bodyTooLarge,
        ),
      );
      if (bodyTooLarge) request.response.persistentConnection = false;
      await _write(request, response);
    } catch (e) {
      log.warning('Request failed: ${e.runtimeType}');
      try {
        request.response.statusCode = 500;
        await request.response.close();
      } catch (_) {
        // The client has gone away.
      }
    } finally {
      _inFlight--;
    }
  }

  /// The body as text, or null with `true` when it is over the limit.
  static Future<(String?, bool)> _readBody(HttpRequest request) async {
    final bytes = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in request) {
      total += chunk.length;
      if (total > McpLimits.maxBodyBytes) return (null, true);
      bytes.add(chunk);
    }
    final Uint8List data = bytes.takeBytes();
    return (utf8.decode(data, allowMalformed: true), false);
  }

  static Future<void> _write(HttpRequest request, McpResponse response) async {
    final output = request.response;
    output.statusCode = response.status;
    response.headers.forEach(output.headers.set);
    if (response.body != null) output.write(response.body);
    await output.close();
  }
}
