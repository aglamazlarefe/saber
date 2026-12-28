import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saber/data/backup/drive/drive_auth.dart';
import 'package:saber/data/backup/drive/drive_backup_store.dart';
import 'package:saber/data/backup/drive/drive_loopback.dart';

class MemoryStorage implements DriveStorage {
  new([Map<String, String>? values]) : values = {...?values};

  new signedIn()
    : this({
        DriveAuth.refreshTokenKey: 'refresh-1',
        DriveAuth.accountKey: 'user@example.com',
      });

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class FakeLoopback implements DriveLoopback {
  @override
  final port = 54321;

  var isClosed = false;

  @override
  Future<void> close() async => isClosed = true;
}

class FakeFile {
  new({
    required this.name,
    required this.properties,
    required this.createdTime,
    this.bytes = const [],
  });

  final String name;
  final Map<String, Object?> properties;
  final DateTime createdTime;
  List<int> bytes;
  var trashed = false;

  /// Overrides the real checksum.
  String? checksum;
}

/// The small part of Google's servers that the store uses.
class FakeGoogle {
  final files = <String, FakeFile>{};
  final requests = <http.Request>[];
  final _sessions =
      <String, ({FakeFile file, BytesBuilder received, int size})>{};
  var _nextId = 1;
  var _nextToken = 1;
  var pageSize = 100;

  /// Answers a request instead of this fake, unless it returns null.
  Future<http.Response?> Function(http.Request request)? intercept;

  late final client = MockClient((request) async {
    requests.add(request);
    return await intercept?.call(request) ?? handle(request);
  });

  Iterable<http.Request> to(String method, String path) =>
      requests.where((r) => r.method == method && r.url.path == path);

  Iterable<http.Request> get chunks => requests.where((r) => r.method == 'PUT');

  String addBackup(String name, DateTime createdTime, List<int> bytes) => _add(
    FakeFile(
      name: name,
      properties: {'saberBackup': '1'},
      createdTime: createdTime,
      bytes: bytes,
    ),
  );

  Iterable<FakeFile> get folders =>
      files.values.where((f) => f.properties.containsKey('saberBackupFolder'));

  Iterable<FakeFile> get backups =>
      files.values.where((f) => f.properties.containsKey('saberBackup'));

  void expireSessions() => _sessions.clear();

  String _add(FakeFile file) {
    final id = 'file${_nextId++}';
    files[id] = file;
    return id;
  }

  http.Response handle(http.Request request) {
    final path = request.url.path;
    final query = request.url.queryParameters;
    if (path == '/token') {
      return json({
        'access_token': 'access-${_nextToken++}',
        'expires_in': 3600,
        'scope': DriveAuth.scope,
        if (request.bodyFields['grant_type'] == 'authorization_code')
          'refresh_token': 'refresh-new',
      });
    }
    if (path == '/revoke') return http.Response('', 200);
    if (path == '/drive/v3/about') {
      return json({
        'user': {'emailAddress': 'user@example.com'},
      });
    }
    if (request.method == 'PUT') return _receive(request);

    if (path == '/upload/drive/v3/files') {
      final body = jsonDecode(request.body) as Map<String, Object?>;
      final parent = files[(body['parents'] as List).single];
      if (parent == null) return error(404, 'notFound');
      final session = 'session${_nextId++}';
      _sessions[session] = (
        file: _fromJson(body),
        received: BytesBuilder(),
        size: int.parse(request.headers['X-Upload-Content-Length']!),
      );
      return http.Response(
        '',
        200,
        headers: {'location': 'https://www.googleapis.com/$session'},
      );
    }

    if (path == '/drive/v3/files') {
      return request.method == 'POST'
          ? json({
              'id': _add(
                _fromJson(jsonDecode(request.body) as Map<String, Object?>),
              ),
            })
          : _list(query);
    }

    final id = path.split('/').last;
    final file = files[id];
    if (file == null) return error(404, 'notFound');
    if (request.method == 'DELETE') {
      files.remove(id);
      return http.Response('', 204);
    }
    if (query['alt'] != 'media') return json(_metadata(id));
    final range = request.headers['Range'];
    if (range == null) return http.Response.bytes(file.bytes, 200);
    final start = int.parse(RegExp(r'^bytes=(\d+)-$').firstMatch(range)![1]!);
    return http.Response.bytes(file.bytes.sublist(start), 206);
  }

  http.Response _list(Map<String, String> query) {
    final mark = RegExp("key='(.*?)'").firstMatch(query['q']!)![1]!;
    final ids = [
      for (final MapEntry(key: id, value: file) in files.entries)
        if (file.properties.containsKey(mark) && !file.trashed) id,
    ];
    final start = int.parse(query['pageToken'] ?? '0');
    final end = start + pageSize;
    return json({
      'files': ids.skip(start).take(pageSize).map(_metadata).toList(),
      if (end < ids.length) 'nextPageToken': '$end',
    });
  }

  http.Response _receive(http.Request request) {
    final session = _sessions[request.url.path.substring(1)];
    if (session == null) return error(404, 'notFound');
    final (:file, :received, :size) = session;
    final range = request.headers['Content-Range']!;
    final chunk = RegExp(r'^bytes (\d+)-(\d+)/\d+$').firstMatch(range);
    if (chunk != null) {
      if (int.parse(chunk[1]!) != received.length) {
        return error(400, 'badRequest');
      }
      received.add(request.bodyBytes);
    }
    if (received.length == size) {
      file.bytes = received.toBytes();
      return json(_metadata(_add(file)));
    }
    return resumeAt(received.length);
  }

  FakeFile _fromJson(Map<String, Object?> body) => FakeFile(
    name: body['name'] as String,
    properties: body['appProperties'] as Map<String, Object?>,
    createdTime: .utc(2026, 12, 28),
  );

  Map<String, Object?> _metadata(String id) {
    final file = files[id]!;
    return {
      'id': id,
      'name': file.name,
      'trashed': file.trashed,
      'size': '${file.bytes.length}',
      'md5Checksum': file.checksum ?? '${md5.convert(file.bytes)}',
      'createdTime': file.createdTime.toIso8601String(),
    };
  }

  static http.Response resumeAt(int offset) => http.Response(
    '',
    308,
    headers: {if (offset > 0) 'range': 'bytes=0-${offset - 1}'},
  );

  static http.Response json(Map<String, Object?> body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  static http.Response error(int status, String reason) => json({
    'error': {
      'code': status,
      'errors': [
        {'domain': 'global', 'reason': reason, 'message': 'secret details'},
      ],
    },
  }, status);
}

DriveBackupStore createStore({
  required DriveStorage storage,
  required http.Client client,
  String clientId = 'client-id',
  DateTime Function()? now,
  Future<bool> Function(Uri url)? launchBrowser,
  Future<DriveLoopback> Function(DriveRedirectHandler handler)? bindLoopback,
  Duration signInTimeout = const Duration(minutes: 10),
  List<Duration>? sleeps,
}) => DriveBackupStore(
  clientId: clientId,
  clientSecret: 'client-secret',
  storage: storage,
  client: client,
  now: now ?? () => DateTime.utc(2026, 12, 28),
  sleep: (duration) async => sleeps?.add(duration),
  launchBrowser: launchBrowser ?? (_) async => true,
  isTurkish: () => false,
  bindLoopback: bindLoopback ?? (_) async => FakeLoopback(),
  waitUntilForeground: () async {},
  signInTimeout: signInTimeout,
  chunkSize: 256 * 1024,
);
