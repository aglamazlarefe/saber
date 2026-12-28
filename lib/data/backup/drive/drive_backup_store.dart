import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:saber/data/backup/drive/drive_auth.dart';
import 'package:saber/data/backup/drive/drive_http.dart';
import 'package:saber/data/backup/drive/drive_loopback.dart';
import 'package:saber/data/backup/remote_backup.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:url_launcher/url_launcher.dart';

/// Keeps backups in a Google Drive folder, without Google Play Services.
class DriveBackupStore implements RemoteBackupStore {
  @visibleForTesting
  new({
    this._clientId = const String.fromEnvironment('GOOGLE_CLIENT_ID'),
    String clientSecret = const String.fromEnvironment('GOOGLE_CLIENT_SECRET'),
    http.Client? client,
    this._storage = const SecureDriveStorage(),
    DateTime Function() now = DateTime.now,
    Future<void> Function(Duration duration)? sleep,
    Future<bool> Function(Uri url) launchBrowser = _launchExternally,
    bool Function() isTurkish = _isAppTurkish,
    Future<DriveLoopback> Function(DriveRedirectHandler handler) bindLoopback =
        HttpDriveLoopback.bind,
    Future<void> Function() waitUntilForeground = waitUntilForeground,
    Duration signInTimeout = const Duration(minutes: 10),
    this._chunkSize = 2 * 1024 * 1024,
  }) : assert(_chunkSize > 0 && _chunkSize % (256 * 1024) == 0),
       _http = DriveHttp(client: client, sleep: sleep) {
    _auth = DriveAuth(
      clientId: _clientId,
      clientSecret: clientSecret,
      http: _http,
      storage: _storage,
      now: now,
      launchBrowser: launchBrowser,
      isTurkish: isTurkish,
      bindLoopback: bindLoopback,
      waitUntilForeground: waitUntilForeground,
      signInTimeout: signInTimeout,
    );
    if (isConfigured) unawaited(_auth.loadAccount());
  }

  static final instance = DriveBackupStore();

  static const folderName = 'Saber Yedekleri';
  static const _folderMimeType = 'application/vnd.google-apps.folder';

  /// The keys in `appProperties` that mark what this app created.
  static const _backupMark = 'saberBackup';
  static const _folderMark = 'saberBackupFolder';

  static const _fileFields = 'id,name,size,md5Checksum,createdTime';
  static const _maxSessionRestarts = 2;
  static const _chunkTimeout = Duration(minutes: 3);
  static const _stallTimeout = Duration(seconds: 60);

  static final _log = Logger('DriveBackupStore');

  final String _clientId;
  final DriveHttp _http;
  final DriveStorage _storage;
  final int _chunkSize;
  late final DriveAuth _auth;

  @override
  bool get isConfigured => _clientId.isNotEmpty;

  @override
  ValueListenable<String?> get account => _auth.account;

  @override
  Future<void> signIn() => _guard(_auth.signIn);

  @override
  void cancelSignIn() => _auth.cancelSignIn();

  @override
  Future<void> signOut() => _guard(_auth.signOut);

  @override
  Future<RemoteBackup> upload(
    File zip, {
    void Function(double progress)? onProgress,
  }) => _guard(() async {
    final size = await zip.length();
    final checksum = await _md5Of(zip);

    var file = await _uploadFile(zip, size, onProgress);
    final id = file['id'];
    if (id is! String) {
      throw const RemoteBackupException(.other, 'Upload returned no id');
    }
    if (file['md5Checksum'] == null || file['size'] == null) {
      file = await _getFile(id);
    }
    if (!_matches(file, size: size, checksum: checksum)) {
      await _deleteBadUpload(id);
      throw const RemoteBackupException(.corrupted, 'Uploaded copy differs');
    }
    onProgress?.call(1);
    return _parseBackup(file);
  });

  @override
  Future<List<RemoteBackup>> list() => _guard(() async {
    final backups = <RemoteBackup>[];
    String? pageToken;
    do {
      final json = await _json(
        'GET',
        _api('/files', {
          'q': _markedQuery(_backupMark),
          'spaces': 'drive',
          'orderBy': 'createdTime desc',
          'pageSize': '100',
          'fields': 'nextPageToken,files($_fileFields)',
          'pageToken': ?pageToken,
        }),
      );
      final files = json['files'] as List? ?? const [];
      backups.addAll(files.cast<Map<String, Object?>>().map(_parseBackup));
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return backups..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  });

  @override
  Future<void> download(
    RemoteBackup backup,
    File target, {
    void Function(double progress)? onProgress,
  }) => _guard(() async {
    final file = await _getFile(backup.id);
    final size = int.parse(file['size'] as String);
    final temp = File('${target.path}.part');
    try {
      await _downloadTo(temp, backup.id, size, onProgress);
      if (!_matches(
        file,
        size: await temp.length(),
        checksum: await _md5Of(temp),
      )) {
        throw const RemoteBackupException(
          .corrupted,
          'Downloaded copy differs',
        );
      }
      await temp.rename(target.path);
    } finally {
      if (temp.existsSync()) await temp.delete();
    }
    onProgress?.call(1);
  });

  @override
  Future<void> delete(RemoteBackup backup) =>
      _guard(() => _deleteFile(backup.id));

  // Upload

  /// Returns the metadata of the uploaded file.
  Future<Map<String, Object?>> _uploadFile(
    File zip,
    int size,
    void Function(double progress)? onProgress,
  ) async {
    final reader = await zip.open();
    try {
      for (var restarts = 0; restarts <= _maxSessionRestarts; restarts++) {
        final session = await _startSession(zip.uri.pathSegments.last, size);
        final file = await _sendChunks(session, reader, size, onProgress);
        if (file != null) return file;
        _log.info('The upload session is gone, starting again');
      }
    } finally {
      await reader.close();
    }
    throw const RemoteBackupException(
      .network,
      'Upload sessions keep expiring',
    );
  }

  Future<Uri> _startSession(String name, int size) async {
    Future<http.Response> start(String folderId) => _request(
      'POST',
      .https('www.googleapis.com', '/upload/drive/v3/files', {
        'uploadType': 'resumable',
        'fields': _fileFields,
      }),
      headers: {
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': 'application/zip',
        'X-Upload-Content-Length': '$size',
      },
      body: {
        'name': name,
        'mimeType': 'application/zip',
        'parents': [folderId],
        'appProperties': {_backupMark: '1'},
      },
    );

    var response = await start(await _ensureFolder());
    if (response.statusCode == 404) {
      // The folder was deleted since we checked it.
      await _storage.delete(DriveAuth.folderIdKey);
      response = await start(await _ensureFolder());
    }
    if (response.statusCode != 200) throw driveException(response);

    final session = Uri.tryParse(response.headers['location'] ?? '');
    if (session == null ||
        session.scheme != 'https' ||
        !session.host.endsWith('.googleapis.com')) {
      throw const RemoteBackupException(.other, 'No upload session');
    }
    return session;
  }

  /// Returns the file's metadata, or null if the session no longer exists.
  Future<Map<String, Object?>?> _sendChunks(
    Uri session,
    RandomAccessFile reader,
    int size,
    void Function(double progress)? onProgress,
  ) async {
    var offset = 0;
    var furthest = 0;
    var failures = 0;
    // After a failure only the server knows how much it has received.
    var askForOffset = false;

    while (true) {
      http.Response? response;
      RemoteBackupException? error;
      final wasQuestion = askForOffset;
      final token = await _auth.accessToken();
      final List<int> chunk;
      if (wasQuestion) {
        chunk = const [];
      } else {
        await reader.setPosition(offset);
        chunk = await reader.read(min(_chunkSize, size - offset));
        if (chunk.length != min(_chunkSize, size - offset)) {
          throw const RemoteBackupException(.other, 'The file got shorter');
        }
      }

      try {
        response = await _http.send(
          'PUT',
          session,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Range': chunk.isEmpty
                ? 'bytes */$size'
                : 'bytes $offset-${offset + chunk.length - 1}/$size',
          },
          body: chunk,
          timeout: _chunkTimeout,
        );
      } on RemoteBackupException catch (e) {
        if (e.kind != .network) rethrow;
        error = e;
      }

      switch (response?.statusCode) {
        case 200 || 201:
          return decodeJsonObject(response!) ??
              (throw const RemoteBackupException(
                .other,
                'Unreadable response',
              ));
        case 404 || 410:
          return null;
        case 308:
          offset = _receivedBytes(response!, size);
          askForOffset = offset >= size;
          if (offset > furthest) {
            furthest = offset;
            failures = 0;
            onProgress?.call(offset / size);
            if (!askForOffset) continue;
          } else if (wasQuestion && !askForOffset) {
            continue;
          }
          error = const .new(.network, 'The upload makes no progress');
        case 401:
          _auth.invalidate(token);
          askForOffset = true;
          error = driveException(response!);
        case _?:
          if (!isTransient(response!)) throw driveException(response);
          askForOffset = true;
          error = driveException(response);
        case null:
          askForOffset = true;
      }

      if (failures >= DriveHttp.maxRetries) throw error!;
      await _http.backOff(failures++, response?.headers['retry-after']);
    }
  }

  /// Reads how much the server has from a header like `bytes=0-42`.
  static int _receivedBytes(http.Response response, int size) {
    final range = response.headers['range'];
    if (range == null) return 0;
    final match = RegExp(r'^bytes=0-(\d+)$').firstMatch(range.trim());
    final last = int.tryParse(match?.group(1) ?? '');
    if (last == null || last >= size) {
      throw const RemoteBackupException(.other, 'Unexpected upload range');
    }
    return last + 1;
  }

  Future<void> _deleteBadUpload(String id) async {
    try {
      await _deleteFile(id);
    } on RemoteBackupException catch (e) {
      _log.warning('Failed to delete a corrupted upload', e);
    }
  }

  // Download

  Future<void> _downloadTo(
    File temp,
    String id,
    int size,
    void Function(double progress)? onProgress,
  ) async {
    final writer = await temp.open(mode: .write);
    try {
      var offset = 0;
      var failures = 0;
      while (offset < size) {
        final before = offset;
        RemoteBackupException error;
        String? retryAfter;
        final token = await _auth.accessToken();
        try {
          final response = await _http.open(
            'GET',
            _api('/files/$id', {'alt': 'media'}),
            headers: {
              'Authorization': 'Bearer $token',
              if (offset > 0) 'Range': 'bytes=$offset-',
            },
          );
          if (response.statusCode == 200 || response.statusCode == 206) {
            if (response.statusCode == 200 && offset > 0) {
              // The server ignored the range and sends everything again.
              offset = 0;
              await writer.setPosition(0);
              await writer.truncate(0);
            }
            await for (final data in response.stream.timeout(_stallTimeout)) {
              if (offset + data.length > size) {
                throw const RemoteBackupException(.corrupted, 'Too much data');
              }
              await writer.writeFrom(data);
              offset += data.length;
              onProgress?.call(offset / size);
            }
            if (offset == size) break;
            error = const .new(.network, 'The download ended early');
          } else {
            final whole = await http.Response.fromStream(response)
                .timeout(_stallTimeout);
            error = driveException(whole);
            retryAfter = whole.headers['retry-after'];
            if (whole.statusCode == 401) {
              _auth.invalidate(token);
            } else if (!isTransient(whole)) {
              throw error;
            }
          }
        } on RemoteBackupException catch (e) {
          if (e.kind != .network) rethrow;
          error = e;
        } catch (e) {
          error = asNetworkError(e) ?? (throw e);
        }
        if (offset > before) failures = 0;
        if (failures >= DriveHttp.maxRetries) throw error;
        await _http.backOff(failures++, retryAfter);
      }
      await writer.flush();
    } finally {
      await writer.close();
    }
  }

  // Files and folders

  /// Returns the id of the backup folder, creating it if there is none.
  Future<String> _ensureFolder() async {
    final storedId = await _storage.read(DriveAuth.folderIdKey);
    if (storedId != null) {
      final response = await _request(
        'GET',
        _api('/files/$storedId', {'fields': 'id,trashed'}),
      );
      if (response.statusCode == 200) {
        if (decodeJsonObject(response)?['trashed'] == false) return storedId;
      } else if (response.statusCode != 404) {
        throw driveException(response);
      }
    }

    final found = await _json(
      'GET',
      _api('/files', {
        'q': "mimeType='$_folderMimeType' and ${_markedQuery(_folderMark)}",
        'spaces': 'drive',
        'orderBy': 'createdTime',
        'pageSize': '1',
        'fields': 'files(id)',
      }),
    );
    final folder =
        (found['files'] as List?)?.firstOrNull as Map<String, Object?>? ??
        await _json(
          'POST',
          _api('/files', {'fields': 'id'}),
          body: {
            'name': folderName,
            'mimeType': _folderMimeType,
            'appProperties': {_folderMark: '1'},
          },
        );
    final id = folder['id'] as String;
    await _storage.write(DriveAuth.folderIdKey, id);
    return id;
  }

  Future<Map<String, Object?>> _getFile(String id) =>
      _json('GET', _api('/files/$id', {'fields': _fileFields}));

  Future<void> _deleteFile(String id) async {
    final response = await _request('DELETE', _api('/files/$id'));
    // It's fine if the file is already gone.
    if (response.statusCode == 404) return;
    if (response.statusCode ~/ 100 != 2) throw driveException(response);
  }

  static String _markedQuery(String mark) =>
      "trashed=false and appProperties has { key='$mark' and value='1' }";

  static bool _matches(
    Map<String, Object?> file, {
    required int size,
    required String checksum,
  }) => file['size'] == '$size' && file['md5Checksum'] == checksum;

  static RemoteBackup _parseBackup(Map<String, Object?> file) => .new(
    id: file['id'] as String,
    name: file['name'] as String,
    size: int.parse(file['size'] as String),
    createdAt: DateTime.parse(file['createdTime'] as String),
  );

  static Future<String> _md5Of(File file) async =>
      '${await md5.bind(file.openRead()).first}';

  // Requests

  static Uri _api(String path, [Map<String, String>? query]) =>
      .https('www.googleapis.com', '/drive/v3$path', query);

  Future<Map<String, Object?>> _json(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final response = await _request(
      method,
      uri,
      headers: {
        if (body != null) 'Content-Type': 'application/json; charset=UTF-8',
      },
      body: body,
    );
    if (response.statusCode != 200) throw driveException(response);
    return decodeJsonObject(response) ??
        (throw const RemoteBackupException(.other, 'Unreadable response'));
  }

  /// Sends an authorized request, renewing the token once if it is refused.
  Future<http.Response> _request(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    Map<String, Object?>? body,
  }) async {
    Future<http.Response> send(String token) => _http.sendRetrying(
      method,
      uri,
      headers: {...headers, 'Authorization': 'Bearer $token'},
      body: body == null ? null : utf8.encode(jsonEncode(body)),
    );

    final token = await _auth.accessToken();
    final response = await send(token);
    if (response.statusCode != 401) return response;
    _auth.invalidate(token);
    return send(await _auth.accessToken());
  }

  /// Makes sure that callers only ever see a [RemoteBackupException].
  Future<T> _guard<T>(Future<T> Function() action) async {
    if (!isConfigured) {
      throw const RemoteBackupException(.other, 'Google Drive not configured');
    }
    try {
      return await action();
    } on RemoteBackupException {
      rethrow;
    } on FileSystemException catch (e) {
      throw RemoteBackupException(.other, e.osError?.message ?? e.message);
    } catch (e, st) {
      // Only the type, because the text could quote a response.
      _log.severe('Unexpected ${e.runtimeType}', null, st);
      throw RemoteBackupException(.other, '${e.runtimeType}');
    }
  }
}

Future<bool> _launchExternally(Uri url) =>
    launchUrl(url, mode: .externalApplication);

bool _isAppTurkish() => LocaleSettings.currentLocale.languageCode == 'tr';
