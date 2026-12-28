import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';

const _token = 'test-token';
const _port = 8766;

McpEndpoint _endpoint() => McpEndpoint(
  port: _port,
  tokenProvider: () => _token,
  tools: [
    McpToolDef(
      name: 'echo',
      description: 'Echoes the input.',
      inputSchema: const {'type': 'object'},
      readOnly: true,
      handler: (args) async => {'got': args['x']},
    ),
    McpToolDef(
      name: 'fail',
      description: 'Always fails with a message.',
      inputSchema: const {'type': 'object'},
      readOnly: true,
      handler: (args) async => throw const McpToolError('Nope.'),
    ),
  ],
);

McpRequest _post(
  Object body, {
  Map<String, String> headers = const {},
  String? token = _token,
}) => McpRequest(
  method: 'POST',
  path: '/mcp',
  headers: {
    'host': '127.0.0.1:$_port',
    'content-type': 'application/json',
    'authorization': ?(token == null ? null : 'Bearer $token'),
    ...headers,
  },
  body: body is String ? body : jsonEncode(body),
);

Map<String, Object?> _json(McpResponse response) =>
    jsonDecode(response.body!) as Map<String, Object?>;

Map<String, Object?> _call(String method, [Object? params]) => {
  'jsonrpc': '2.0',
  'id': 1,
  'method': method,
  'params': ?params,
};

void main() {
  group('handshake', () {
    test('echoes a supported protocol version', () async {
      final response = await _endpoint().handle(
        _post(
          _call('initialize', {
            'protocolVersion': '2025-03-26',
            'capabilities': {},
            'clientInfo': {'name': 'test', 'version': '1'},
          }),
        ),
      );
      expect(response.status, 200);
      final result = _json(response)['result'] as Map;
      expect(result['protocolVersion'], '2025-03-26');
      expect(result['capabilities'], {
        'tools': {'listChanged': false},
      });
    });

    test('offers the latest version for an unknown one', () async {
      final response = await _endpoint().handle(
        _post(_call('initialize', {'protocolVersion': '1999-01-01'})),
      );
      final result = _json(response)['result'] as Map;
      expect(result['protocolVersion'], McpEndpoint.latestProtocolVersion);
    });

    test('notifications get 202 and no body', () async {
      final response = await _endpoint().handle(
        _post({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
      );
      expect(response.status, 202);
      expect(response.body, isNull);
    });

    test('a client response (no method) gets 202', () async {
      final response = await _endpoint().handle(
        _post({'jsonrpc': '2.0', 'id': 7, 'result': {}}),
      );
      expect(response.status, 202);
    });

    test('ping returns an empty result', () async {
      final response = await _endpoint().handle(_post(_call('ping')));
      expect(_json(response)['result'], {});
    });

    test('tools/list describes tools with read-only hints', () async {
      final response = await _endpoint().handle(_post(_call('tools/list')));
      final tools = (_json(response)['result'] as Map)['tools'] as List;
      final echo = tools.first as Map;
      expect(echo['name'], 'echo');
      expect((echo['annotations'] as Map)['readOnlyHint'], isTrue);
      expect(echo['inputSchema'], isA<Map<String, Object?>>());
    });
  });

  group('JSON-RPC errors', () {
    test('invalid JSON is a parse error', () async {
      final response = await _endpoint().handle(_post('{not json'));
      expect(response.status, 400);
      expect((_json(response)['error'] as Map)['code'], -32700);
    });

    test('unknown method is method not found', () async {
      final response = await _endpoint().handle(_post(_call('nope')));
      expect((_json(response)['error'] as Map)['code'], -32601);
    });

    test('batches are refused', () async {
      final response = await _endpoint().handle(_post([_call('ping')]));
      expect(response.status, 400);
      expect((_json(response)['error'] as Map)['code'], -32600);
    });

    test('an object without method or result is invalid', () async {
      final response = await _endpoint().handle(_post({'id': 1}));
      expect(response.status, 400);
      expect((_json(response)['error'] as Map)['code'], -32600);
    });

    test('an unknown tool is invalid params', () async {
      final response = await _endpoint().handle(
        _post(_call('tools/call', {'name': 'missing'})),
      );
      expect((_json(response)['error'] as Map)['code'], -32602);
    });

    test('tool arguments reach the tool', () async {
      final response = await _endpoint().handle(
        _post(
          _call('tools/call', {
            'name': 'echo',
            'arguments': {'x': 'hi'},
          }),
        ),
      );
      final result = _json(response)['result'] as Map;
      expect(result['isError'], isFalse);
      final text = ((result['content'] as List).first as Map)['text'];
      expect(jsonDecode(text as String), {'got': 'hi'});
    });

    test('a tool failure is reported inside the result', () async {
      final response = await _endpoint().handle(
        _post(_call('tools/call', {'name': 'fail'})),
      );
      final result = _json(response)['result'] as Map;
      expect(result['isError'], isTrue);
      expect(((result['content'] as List).first as Map)['text'], 'Nope.');
    });
  });

  group('HTTP checks', () {
    test('GET is not allowed', () async {
      final response = await _endpoint().handle(
        const McpRequest(
          method: 'GET',
          path: '/mcp',
          headers: {
            'host': '127.0.0.1:$_port',
            'authorization': 'Bearer $_token',
          },
        ),
      );
      expect(response.status, 405);
    });

    test('a missing or wrong token gets 401', () async {
      expect(
        (await _endpoint().handle(_post(_call('ping'), token: null))).status,
        401,
      );
      expect(
        (await _endpoint().handle(_post(_call('ping'), token: 'nope'))).status,
        401,
      );
    });

    test('the Host header must be loopback on this port', () async {
      final response = await _endpoint().handle(
        _post(_call('ping'), headers: {'host': 'evil.example:$_port'}),
      );
      expect(response.status, 403);
    });

    test('an Origin header is refused, even with a valid token', () async {
      final response = await _endpoint().handle(
        _post(_call('ping'), headers: {'origin': 'https://example.com'}),
      );
      expect(response.status, 403);
    });

    test('other paths are not found', () async {
      final response = await _endpoint().handle(
        const McpRequest(method: 'POST', path: '/other', headers: {}),
      );
      expect(response.status, 404);
    });

    test('only JSON bodies are accepted', () async {
      final response = await _endpoint().handle(
        _post(_call('ping'), headers: {'content-type': 'text/plain'}),
      );
      expect(response.status, 415);
    });

    test('an oversized body is refused', () async {
      final response = await _endpoint().handle(
        const McpRequest(
          method: 'POST',
          path: '/mcp',
          headers: {
            'host': '127.0.0.1:$_port',
            'authorization': 'Bearer $_token',
            'content-type': 'application/json',
          },
          bodyTooLarge: true,
        ),
      );
      expect(response.status, 413);
    });

    test('an unsupported protocol version header is refused', () async {
      final response = await _endpoint().handle(
        _post(_call('ping'), headers: {'mcp-protocol-version': '1999-01-01'}),
      );
      expect(response.status, 400);
    });
  });
}
