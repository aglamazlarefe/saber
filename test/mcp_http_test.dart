import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/mcp/mcp_http_server.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';

void main() {
  test('a real loopback request is answered over HTTP', () async {
    // flutter_test blocks real HTTP clients, so lift that for this test only.
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previous);

    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();

    const token = 'loopback-test-token';
    final server = McpHttpServer();
    await server.start(
      port,
      McpEndpoint(port: port, tokenProvider: () => token, tools: const []),
    );
    addTearDown(server.close);

    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    Future<(int, String)> send(
      String method, {
      String? auth = 'Bearer $token',
      Object? body,
    }) async {
      final request = await client.openUrl(
        method,
        Uri.parse('http://127.0.0.1:$port/mcp'),
      );
      request.headers.contentType = ContentType.json;
      if (auth != null) request.headers.set('authorization', auth);
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return (response.statusCode, text);
    }

    final ping = await send(
      'POST',
      body: {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'},
    );
    expect(ping.$1, 200);
    expect(jsonDecode(ping.$2)['result'], {});

    final noToken = await send(
      'POST',
      auth: null,
      body: {'jsonrpc': '2.0', 'id': 2, 'method': 'ping'},
    );
    expect(noToken.$1, 401);

    final wrongToken = await send(
      'POST',
      auth: 'Bearer not-the-token',
      body: {'jsonrpc': '2.0', 'id': 3, 'method': 'ping'},
    );
    expect(wrongToken.$1, 401);

    final get = await send('GET');
    expect(get.$1, 405);
  });
}
