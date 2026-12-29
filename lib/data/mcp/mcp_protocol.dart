import 'dart:convert';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:saber/data/mcp/mcp_security.dart';

/// An HTTP request, after the socket layer has read it.
class McpRequest {
  const new({
    required this.method,
    required this.path,
    required this.headers,
    this.body = '',
    this.bodyTooLarge = false,
  });

  final String method;
  final String path;

  /// Header names in lower case.
  final Map<String, String> headers;
  final String body;
  final bool bodyTooLarge;
}

class McpResponse {
  const new(this.status, {this.body, this.headers = const {}});

  final int status;
  final String? body;
  final Map<String, String> headers;
}

/// A tool failure that is shown to Claude as the message.
class McpToolError implements Exception {
  const new(this.message);

  final String message;
}

/// A tool result that is an image. Other results are sent as JSON text.
class McpImageResult {
  const new({required this.bytes, required this.mimeType, required this.text});

  final Uint8List bytes;
  final String mimeType;

  /// Tells Claude what the image is.
  final String text;
}

class McpToolDef {
  const new({
    required this.name,
    required this.description,
    required this.inputSchema,
    required this.readOnly,
    required this.handler,
    this.isEnabled,
  });

  final String name;
  final String description;
  final Map<String, Object?> inputSchema;

  /// Whether the tool only reads. Tools that change something must say so.
  final bool readOnly;
  final Future<Object?> Function(Map<String, Object?> arguments) handler;

  /// Checked on every request. A tool that is off behaves as if it didn't
  /// exist.
  final bool Function()? isEnabled;
}

/// Model Context Protocol over Streamable HTTP, with plain JSON responses.
///
/// Works on requests only, so it can be tested without sockets.
/// The socket layer is in mcp_http_server.dart.
class McpEndpoint {
  new({
    required this.port,
    required this.tokenProvider,
    required this.tools,
    this.onAuthenticatedRequest,
  });

  static final log = Logger('McpEndpoint');

  static const latestProtocolVersion = '2025-06-18';
  static const supportedProtocolVersions = ['2025-06-18', '2025-03-26'];
  static const serverName = 'Saber';

  final int port;

  /// Read on every request, so a new token takes effect at once.
  final String Function() tokenProvider;
  final List<McpToolDef> tools;
  Iterable<McpToolDef> get _enabledTools =>
      tools.where((tool) => tool.isEnabled?.call() ?? true);
  final void Function()? onAuthenticatedRequest;

  Future<McpResponse> handle(McpRequest request) async {
    if (request.path != '/mcp') return _status(404);

    // Stops DNS rebinding: only the loopback names are accepted.
    if (!McpSecurity.isAllowedHost(request.headers['host'], port)) {
      log.warning('Rejected a request with an unexpected Host');
      return _status(403);
    }
    // Browsers send Origin; Claude Code doesn't. Refuse any browser request.
    if (request.headers.containsKey('origin')) {
      log.warning('Rejected a request with an Origin header');
      return _status(403);
    }

    final token = McpSecurity.bearerToken(request.headers['authorization']);
    if (!McpSecurity.tokensMatch(token, tokenProvider())) {
      return const McpResponse(
        401,
        headers: {'www-authenticate': 'Bearer', 'cache-control': 'no-store'},
      );
    }
    onAuthenticatedRequest?.call();

    // No server-initiated stream, so GET (and DELETE) are not supported.
    if (request.method != 'POST') {
      return const McpResponse(405, headers: {'allow': 'POST'});
    }
    if (request.bodyTooLarge) return _status(413);

    final contentType = request.headers['content-type'] ?? '';
    if (!contentType.toLowerCase().startsWith('application/json')) {
      return _status(415);
    }
    final version = request.headers['mcp-protocol-version'];
    if (version != null && !supportedProtocolVersions.contains(version)) {
      return _status(400);
    }

    return _handleMessage(request.body);
  }

  Future<McpResponse> _handleMessage(String body) async {
    Object? message;
    try {
      message = jsonDecode(body);
    } catch (_) {
      return _json(400, _error(null, -32700, 'Parse error'));
    }
    if (message is! Map<String, dynamic>) {
      // Batches were removed in protocol 2025-06-18.
      return _json(400, _error(null, -32600, 'Batches are not supported'));
    }

    final method = message['method'];
    if (method is String) {
      if (!message.containsKey('id')) {
        // Notifications (such as notifications/initialized) get no body.
        return _status(202);
      }
      final id = message['id'];
      if (id is! String && id is! num) {
        return _json(400, _error(null, -32600, 'Invalid request'));
      }
      return _json(200, await _dispatch(id, method, message['params']));
    }
    // A response to a request the server made; the server makes none.
    if (message.containsKey('result') || message.containsKey('error')) {
      return _status(202);
    }
    return _json(400, _error(null, -32600, 'Invalid request'));
  }

  Future<Map<String, Object?>> _dispatch(
    Object id,
    String method,
    Object? params,
  ) async {
    try {
      return switch (method) {
        'initialize' => _initialize(id, params),
        'ping' => _result(id, <String, Object?>{}),
        'tools/list' => _result(id, {
          'tools': [for (final tool in _enabledTools) _toolJson(tool)],
        }),
        'tools/call' => await _callTool(id, params),
        _ => _error(id, -32601, 'Method not found'),
      };
    } catch (e) {
      log.warning('Request failed: ${e.runtimeType}');
      return _error(id, -32603, 'Internal error');
    }
  }

  Map<String, Object?> _initialize(Object id, Object? params) {
    final requested = params is Map ? params['protocolVersion'] : null;
    final version =
        requested is String && supportedProtocolVersions.contains(requested)
        ? requested
        : latestProtocolVersion;
    return _result(id, {
      'protocolVersion': version,
      'capabilities': {
        'tools': {'listChanged': false},
      },
      'serverInfo': {'name': serverName, 'version': '1'},
      'instructions':
          'Access to notes in the folders the user allowed. Existing notes '
          'can only be read, never changed, moved or deleted. '
          'If create_note is listed, it adds new notes. '
          'Proposals are only stored; the user decides whether to apply them.',
    });
  }

  Future<Map<String, Object?>> _callTool(Object id, Object? params) async {
    if (params is! Map || params['name'] is! String) {
      return _error(id, -32602, 'Missing tool name');
    }
    final name = params['name'] as String;
    final tool = _enabledTools.where((tool) => tool.name == name).firstOrNull;
    if (tool == null) return _error(id, -32602, 'Unknown tool');

    final arguments = params['arguments'];
    if (arguments != null && arguments is! Map) {
      return _error(id, -32602, 'Arguments must be an object');
    }

    McpImageResult? image;
    var text = '';
    var isError = false;
    try {
      final value = await tool.handler(
        Map<String, Object?>.from((arguments as Map?) ?? const {}),
      );
      if (value is McpImageResult) {
        if (value.bytes.length > McpLimits.maxImageBytes) {
          throw const McpToolError('The image is too large.');
        }
        image = value;
        text = value.text;
      } else {
        text = jsonEncode(value);
      }
    } on McpToolError catch (e) {
      text = e.message;
      isError = true;
    } catch (e) {
      log.warning('Tool ${tool.name} failed: ${e.runtimeType}');
      text = 'The tool failed.';
      isError = true;
    }
    if (text.length > McpLimits.maxResultChars) {
      text = 'The result is too large. Ask for fewer notes or pages.';
      isError = true;
    }
    return _result(id, {
      'content': [
        if (image != null)
          {
            'type': 'image',
            'data': base64Encode(image.bytes),
            'mimeType': image.mimeType,
          },
        {'type': 'text', 'text': text},
      ],
      'isError': isError,
    });
  }

  static Map<String, Object?> _toolJson(McpToolDef tool) => {
    'name': tool.name,
    'description': tool.description,
    'inputSchema': tool.inputSchema,
    'annotations': {
      'readOnlyHint': tool.readOnly,
      'destructiveHint': false,
      'idempotentHint': tool.readOnly,
      'openWorldHint': false,
    },
  };

  static Map<String, Object?> _result(Object id, Map<String, Object?> result) =>
      {'jsonrpc': '2.0', 'id': id, 'result': result};

  static Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  static McpResponse _json(int status, Map<String, Object?> body) =>
      McpResponse(
        status,
        body: jsonEncode(body),
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        },
      );

  static McpResponse _status(int status) =>
      McpResponse(status, headers: {'cache-control': 'no-store'});
}
