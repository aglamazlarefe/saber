import 'dart:async';
import 'dart:io';

import 'package:saber/data/backup/remote_backup.dart';

typedef LoopbackResponse = ({int status, String body});

/// Decides how to answer the requests reaching the loopback server.
///
/// Only the first request with the right `state` counts. Anything else, such
/// as a favicon request, a reload or a forged redirect, changes nothing.
class DriveRedirectHandler {
  new({required this.state, required this.turkish}) {
    _code.future.ignore();
  }

  final String state;
  final bool turkish;

  final _code = Completer<String>();
  LoopbackResponse? _result;

  /// The authorization code, or a [RemoteBackupException].
  Future<String> get code => _code.future;

  LoopbackResponse handle(String method, Uri uri) {
    if (method != 'GET') return _page(HttpStatus.methodNotAllowed, _invalid);
    if (uri.path.isNotEmpty && uri.path != '/') {
      return _page(HttpStatus.notFound, _invalid);
    }

    final Map<String, String> params;
    try {
      params = uri.queryParameters;
    } on FormatException {
      return _page(HttpStatus.badRequest, _invalid);
    } on ArgumentError {
      return _page(HttpStatus.badRequest, _invalid);
    }
    if (params['state'] != state) {
      return _page(HttpStatus.badRequest, _invalid);
    }

    if (_result case final result?) return result;

    final code = params['code'];
    final error = params['error'];
    if (error != null) {
      _code.completeError(
        RemoteBackupException(
          error == 'access_denied' ? .cancelled : .other,
          'Google refused the sign-in',
        ),
      );
      return _result = _page(HttpStatus.ok, _failed);
    }
    if (code == null || code.isEmpty) {
      return _page(HttpStatus.badRequest, _invalid);
    }
    _code.complete(code);
    return _result = _page(HttpStatus.ok, _succeeded);
  }

  String get _succeeded => turkish
      ? 'İzin alındı. Girişi tamamlamak için Saber uygulamasına dönün.'
      : 'Permission received. Return to Saber to finish signing in.';

  String get _failed => turkish
      ? 'Giriş yapılmadı. Saber uygulamasına dönebilirsiniz.'
      : 'You were not signed in. You can return to Saber.';

  String get _invalid => turkish
      ? 'Bu bağlantı geçerli değil. Girişi Saber uygulamasından başlatın.'
      : 'This link is not valid. Start the sign-in from Saber.';

  LoopbackResponse _page(int status, String text) => (
    status: status,
    body:
        '<!DOCTYPE html><html lang="${turkish ? 'tr' : 'en'}"><head>'
        '<meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width">'
        '<title>Saber</title></head><body><p>$text</p></body></html>',
  );
}

/// A running loopback server.
abstract interface class DriveLoopback {
  int get port;
  Future<void> close();
}

/// Serves a [DriveRedirectHandler] on a random port of 127.0.0.1.
class HttpDriveLoopback implements DriveLoopback {
  new _(this._server);

  final HttpServer _server;

  static Future<DriveLoopback> bind(DriveRedirectHandler handler) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => _answer(request, handler), onError: (_) {});
    return HttpDriveLoopback._(server);
  }

  static Future<void> _answer(
    HttpRequest request,
    DriveRedirectHandler handler,
  ) async {
    try {
      final result = handler.handle(request.method, request.uri);
      final response = request.response
        ..statusCode = result.status
        ..persistentConnection = false
        ..headers.contentType = ContentType.html
        ..headers.set('Cache-Control', 'no-store')
        ..headers.set('Referrer-Policy', 'no-referrer')
        ..headers.set('Content-Security-Policy', "default-src 'none'")
        ..write(result.body);
      await response.close();
    } on IOException {
      // The browser hung up, which doesn't matter: the code is already read.
    }
  }

  @override
  int get port => _server.port;

  /// Stops listening, but lets a page that is being sent finish.
  @override
  Future<void> close() => _server.close();
}
