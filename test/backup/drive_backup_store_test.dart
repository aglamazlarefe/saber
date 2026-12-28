import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saber/data/backup/drive/drive_auth.dart';
import 'package:saber/data/backup/drive/drive_backup_store.dart';
import 'package:saber/data/backup/remote_backup.dart';

import 'drive_fakes.dart';

const _chunk = 256 * 1024;

Matcher _throwsKind(RemoteBackupErrorKind kind) =>
    throwsA(isA<RemoteBackupException>().having((e) => e.kind, 'kind', kind));

void main() {
  late Directory dir;
  late File zip;
  late List<int> bytes;
  late FakeGoogle google;
  late MemoryStorage storage;
  late DriveBackupStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('drive_backup_test');
    bytes = [for (var i = 0; i < 2 * _chunk + 1000; i++) (i * 31) % 251];
    zip = File('${dir.path}/backup.zip')..writeAsBytesSync(bytes);
    google = .new();
    storage = .signedIn();
    store = createStore(storage: storage, client: google.client);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  List<String?> sentRanges() => [
    for (final request in google.chunks) request.headers['Content-Range'],
  ];

  group('Upload', () {
    test('sends chunks and verifies the copy', () async {
      final progress = <double>[];
      final backup = await store.upload(zip, onProgress: progress.add);

      expect(backup.name, 'backup.zip');
      expect(backup.size, bytes.length);
      expect(google.backups.single.bytes, bytes);
      expect(google.folders.single.name, 'Saber Yedekleri');
      expect(sentRanges(), [
        'bytes 0-262143/525288',
        'bytes 262144-524287/525288',
        'bytes 524288-525287/525288',
      ]);
      expect(progress, orderedEquals([...progress]..sort()));
      expect(progress.last, 1);
    });

    test('resumes from what the server has received', () async {
      var puts = 0;
      google.intercept = (request) async {
        if (request.method != 'PUT') return null;
        switch (++puts) {
          case 2:
            // The chunk arrives, but its answer is lost.
            google.handle(request);
            throw const SocketException('reset');
          case 4:
            return http.Response('', 503);
          default:
            return null;
        }
      };
      await store.upload(zip);
      expect(google.backups.single.bytes, bytes);
      expect(sentRanges(), [
        'bytes 0-262143/525288',
        'bytes 262144-524287/525288',
        'bytes */525288',
        'bytes 524288-525287/525288',
        'bytes */525288',
        'bytes 524288-525287/525288',
      ]);
    });

    test('notices that a lost last answer meant success', () async {
      google.intercept = (request) async {
        if (request.headers['Content-Range'] != 'bytes 524288-525287/525288') {
          return null;
        }
        google.handle(request);
        // The fake would store it again when asked, so drop the first copy.
        google.files.removeWhere(
          (_, file) => file.properties.containsKey('saberBackup'),
        );
        throw const SocketException('reset');
      };
      final backup = await store.upload(zip);
      expect(backup.size, bytes.length);
      expect(google.backups, hasLength(1));
    });

    test('gives up after too many network errors', () async {
      google.intercept = (request) async => request.method == 'PUT'
          ? throw const SocketException('unreachable')
          : null;
      await expectLater(store.upload(zip), _throwsKind(.network));
      expect(google.chunks, hasLength(6));
      expect(google.backups, isEmpty);
    });

    test('starts again if the session expired', () async {
      var puts = 0;
      google.intercept = (request) async {
        if (request.method == 'PUT' && ++puts == 2) google.expireSessions();
        return null;
      };
      await store.upload(zip);
      expect(google.to('POST', '/upload/drive/v3/files'), hasLength(2));
      expect(google.backups.single.bytes, bytes);
    });

    test('gives up if sessions keep expiring', () async {
      google.intercept = (request) async =>
          request.method == 'PUT' ? http.Response('', 410) : null;
      await expectLater(store.upload(zip), _throwsKind(.network));
      expect(google.to('POST', '/upload/drive/v3/files'), hasLength(3));
    });

    test('deletes the copy if the checksum differs', () async {
      google.intercept = (request) async {
        if (request.method != 'PUT') return null;
        final response = google.handle(request);
        if (response.statusCode != 200) return response;
        final body = response.body.replaceFirst(
          RegExp('"md5Checksum":"[^"]*"'),
          '"md5Checksum":"0"',
        );
        return http.Response(body, 200);
      };
      await expectLater(store.upload(zip), _throwsKind(.corrupted));
      expect(google.backups, isEmpty);
    });

    test('reports a full Drive without retrying', () async {
      google.intercept = (request) async =>
          request.url.path == '/upload/drive/v3/files'
          ? FakeGoogle.error(403, 'storageQuotaExceeded')
          : null;
      await expectLater(store.upload(zip), _throwsKind(.quotaExceeded));
      expect(google.to('POST', '/upload/drive/v3/files'), hasLength(1));
    });

    test('retries when the rate limit is hit', () async {
      var starts = 0;
      google.intercept = (request) async =>
          request.url.path == '/upload/drive/v3/files' && ++starts == 1
          ? FakeGoogle.error(403, 'userRateLimitExceeded')
          : null;
      await store.upload(zip);
      expect(starts, 2);
    });
  });

  group('Folder', () {
    test('is remembered', () async {
      await store.upload(zip);
      await store.upload(zip);
      expect(google.folders, hasLength(1));
      expect(google.to('POST', '/drive/v3/files'), hasLength(1));
    });

    test('is found again after the id was forgotten', () async {
      await store.upload(zip);
      storage.values.remove(DriveAuth.folderIdKey);
      await store.upload(zip);
      expect(google.folders, hasLength(1));
      expect(storage.values, contains(DriveAuth.folderIdKey));
    });

    test('is created again if it was deleted', () async {
      await store.upload(zip);
      final oldId = storage.values[DriveAuth.folderIdKey];
      google.files.remove(oldId);
      await store.upload(zip);
      expect(google.folders, hasLength(1));
      expect(storage.values[DriveAuth.folderIdKey], isNot(oldId));
    });

    test('is created again if it is in the trash', () async {
      await store.upload(zip);
      google.folders.single.trashed = true;
      await store.upload(zip);
      expect(google.folders, hasLength(2));
    });

    test('may disappear right before the upload', () async {
      var starts = 0;
      google.intercept = (request) async {
        if (request.url.path == '/upload/drive/v3/files' && ++starts == 1) {
          google.files.clear();
        }
        return null;
      };
      await store.upload(zip);
      expect(starts, 2);
      expect(google.backups, hasLength(1));
    });
  });

  test('lists every page, newest first, without trashed files', () async {
    google.pageSize = 2;
    for (var day = 1; day <= 5; day++) {
      google.addBackup('$day.zip', .utc(2026, 12, day), [day]);
    }
    google.backups.first.trashed = true;

    final backups = await store.list();
    expect(
      [for (final backup in backups) backup.name],
      ['5.zip', '4.zip', '3.zip', '2.zip'],
    );
    expect(google.to('GET', '/drive/v3/files'), hasLength(2));
    final query = google.requests.last.url.queryParameters['q'];
    expect(query, contains('trashed=false'));
    expect(query, contains("key='saberBackup' and value='1'"));
  });

  test('deleting a backup that is already gone succeeds', () async {
    google.addBackup('a.zip', .utc(2026), [1]);
    final backup = (await store.list()).single;
    await store.delete(backup);
    await store.delete(backup);
    expect(google.files, isEmpty);
  });

  group('Download', () {
    late File target;
    late RemoteBackup backup;

    setUp(() {
      target = File('${dir.path}/restored.zip');
      final id = google.addBackup('a.zip', .utc(2026), bytes);
      backup = .new(
        id: id,
        name: 'a.zip',
        size: bytes.length,
        createdAt: .utc(2026),
      );
    });

    void expectNoFiles() => expect(
      [for (final file in dir.listSync()) file.uri.pathSegments.last],
      ['backup.zip'],
    );

    test('writes the target', () async {
      await store.download(backup, target);
      expect(target.readAsBytesSync(), bytes);
      expect(File('${target.path}.part').existsSync(), isFalse);
    });

    test('leaves no file if the data is corrupted', () async {
      google.backups.single.checksum = '0';
      await expectLater(
        store.download(backup, target),
        _throwsKind(.corrupted),
      );
      expectNoFiles();
    });

    test('keeps an existing target if the data is corrupted', () async {
      target.writeAsStringSync('old');
      google.backups.single.checksum = '0';
      await expectLater(
        store.download(backup, target),
        _throwsKind(.corrupted),
      );
      expect(target.readAsStringSync(), 'old');
    });

    test('continues after an interruption', () async {
      final ranges = <String?>[];
      final client = MockClient.streaming((request, body) async {
        if (request.url.queryParameters['alt'] != 'media') {
          return google.client.send(
            http.Request(request.method, request.url)
              ..headers.addAll(request.headers)
              ..bodyBytes = await body.toBytes(),
          );
        }
        ranges.add(request.headers['Range']);
        if (ranges.length == 1) {
          return http.StreamedResponse(() async* {
            yield bytes.sublist(0, 1000);
            throw http.ClientException('reset');
          }(), 200);
        }
        return http.StreamedResponse(Stream.value(bytes.sublist(1000)), 206);
      });
      store = createStore(storage: storage, client: client);
      await store.download(backup, target);
      expect(ranges, [null, 'bytes=1000-']);
      expect(target.readAsBytesSync(), bytes);
    });

    test('leaves no file if the network stays away', () async {
      google.intercept = (request) async =>
          request.url.queryParameters['alt'] == 'media'
          ? throw const SocketException('unreachable')
          : null;
      await expectLater(store.download(backup, target), _throwsKind(.network));
      expectNoFiles();
    });
  });
}
