import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_policy.dart';

import 'backup_test_utils.dart';

Matcher throwsKind(BackupErrorKind kind) =>
    throwsA(isA<BackupException>().having((e) => e.kind, 'kind', kind));

void main() {
  late BackupTestFolders folders;

  setUp(() => folders = BackupTestFolders());
  tearDown(() {
    debugAfterCopy = null;
    debugBeforeVerify = null;
    folders.delete();
  });

  final random = Random(1);
  Uint8List randomBytes(int length) =>
      .fromList(List.generate(length, (_) => random.nextInt(256)));

  UnpackedNote unpack(String main, {List<String> existing = const []}) {
    final target = Directory('${folders.root.path}/unpacked');
    if (target.existsSync()) target.deleteSync(recursive: true);
    target.createSync();
    return unpackNote(
      UnpackNoteRequest(
        zip: folders.zipPath,
        note: readBackup(folders.zipPath).notes
            .firstWhere((note) => note.main == main),
        targetFolder: target.path,
        existing: existing,
        remainingBytes: const BackupLimits().maxTotalBytes,
      ),
    );
  }

  test('round trips notes with assets, folders and old formats', () async {
    final asset = randomBytes(700000);
    final files = {
      'a.sbn2': List.filled(600000, 7),
      'a.sbn2.0': asset,
      'a.sbn2.1': <int>[],
      'Işık/ğüş/İ ş.sbn2': randomBytes(1000),
      'old.sbn': [1, 2, 3],
      'old.sbn.0': [4],
    };
    files.forEach(folders.writeNote);

    final result = await folders.createZip();
    expect(result.failedNotes, isEmpty);
    expect(result.noteCount, 3);
    expect(folders.work.listSync(), isEmpty);

    final contents = readBackup(folders.zipPath);
    expect(contents.manifest.noteCount, 3);
    expect(contents.manifest.isComplete, isTrue);
    expect([
      for (final note in contents.notes)
        for (final entry in note.entries) entry.name,
    ], unorderedEquals(files.keys));
    for (final note in contents.notes) {
      final unpacked = unpack(note.main);
      for (final (index, entry) in note.entries.indexed) {
        expect(
          File(unpacked.files[index]).readAsBytesSync(),
          files[entry.name],
          reason: entry.name,
        );
      }
    }
  });

  test('leaves out the trash, previews and other files', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('a.sbn2.p', [1])
      ..writeNote('.saber_trash/1/files/b.sbn2', [1])
      ..writeNote('orphan.sbn2.0', [1])
      ..writeNote('c.txt', [1]);
    await folders.createZip();
    final notes = readBackup(folders.zipPath).notes;
    expect(notes.single.entries.single.name, 'a.sbn2');
  });

  test('waits for a note which is being saved', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('a.sbn2.0', [1]);
    var changes = 0;
    debugAfterCopy = (name) {
      if (name != 'a.sbn2' || changes >= 2) return;
      changes++;
      final now = DateTime.now();
      folders
        ..writeNote('a.sbn2', List.filled(10, changes), modified: now)
        ..writeNote('a.sbn2.0', List.filled(10, changes), modified: now);
    };
    final result = await folders.createZip();
    expect(result.isComplete, isTrue);
    expect(changes, 2);
    final unpacked = unpack('a.sbn2');
    for (final file in unpacked.files) {
      expect(File(file).readAsBytesSync(), List.filled(10, 2));
    }
  });

  test('reports a note which never stops changing', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('b.sbn2', [1]);
    var size = 1;
    debugAfterCopy = (name) {
      if (name == 'a.sbn2') folders.writeNote(name, List.filled(++size, 1));
    };
    final result = await folders.createZip();
    expect(result.isComplete, isFalse);
    expect(result.failedNotes, ['a.sbn2']);
    final contents = readBackup(folders.zipPath);
    expect(contents.manifest.failedNotes, ['a.sbn2']);
    expect(contents.notes.single.main, 'b.sbn2');
  });

  test('finds a note which is moved during the backup', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('b.sbn2', [2]);
    debugAfterCopy = (name) {
      if (name != 'a.sbn2') return;
      File('${folders.notes.path}/b.sbn2')
          .renameSync('${folders.notes.path}/0.sbn2');
    };
    final result = await folders.createZip();
    expect(result.isComplete, isTrue);
    expect(readBackup(folders.zipPath).notes.map((note) => note.main), [
      '0.sbn2',
      'a.sbn2',
    ]);
  });

  test('notes too large to be restored are reported', () async {
    folders
      ..writeNote('a.sbn2', List.filled(100, 1))
      ..writeNote('b.sbn2', [1]);
    final result = await folders.createZip(
      limits: const BackupLimits(maxEntryBytes: 50),
    );
    expect(result.failedNotes, ['a.sbn2']);
  });

  test('a new backup which turns out damaged is an error', () async {
    folders.writeNote('a.sbn2', randomBytes(5000));
    debugBeforeVerify = (path) {
      final bytes = File(path).readAsBytesSync();
      bytes[1000] ^= 0xff;
      File(path).writeAsBytesSync(bytes);
    };
    await expectLater(folders.createZip(), throwsKind(.verificationFailed));
  });

  group('A damaged ZIP', () {
    test('is rejected if cut off', () async {
      folders.writeNote('a.sbn2', randomBytes(5000));
      await folders.createZip();
      final file = File(folders.zipPath);
      final bytes = file.readAsBytesSync();
      for (final length in [0, 10, bytes.length ~/ 2, bytes.length - 30]) {
        file.writeAsBytesSync(bytes.sublist(0, length));
        expect(
          () => readBackup(folders.zipPath),
          throwsA(isA<BackupException>()),
          reason: '$length bytes',
        );
      }
    });

    test('does not unpack a note with a wrong checksum', () async {
      folders.writeNote('a.sbn2.0', randomBytes(5000));
      folders.writeNote('a.sbn2', [1]);
      await folders.createZip();
      final file = File(folders.zipPath);
      final bytes = file.readAsBytesSync();
      bytes[2000] ^= 0xff;
      file.writeAsBytesSync(bytes);
      expect(() => unpack('a.sbn2'), throwsKind(.damaged));
    });

    test('is not a backup without a manifest', () {
      folders.writeForeignZip({
        'a.sbn2': [1],
      }, valid: false);
      expect(() => readBackup(folders.zipPath), throwsKind(.notABackup));
    });
  });

  test('rejects malicious entry names', () {
    for (final name in [
      '../evil.sbn2',
      'a/../../evil.txt',
      '/evil.sbn2',
      'C:/evil.sbn2',
      r'..\evil.sbn2',
      '.saber_trash/evil.sbn2',
    ]) {
      folders.writeForeignZip({
        name: [1],
      });
      expect(
        () => readBackup(folders.zipPath),
        throwsKind(.unsafe),
        reason: name,
      );
    }
  });

  test('counts the size while unpacking, not from the headers', () {
    const realSize = 5000000;
    final file = folders.writeForeignZip({'a.sbn2': Uint8List(realSize)});
    final bytes = file.readAsBytesSync();
    final data = ByteData.sublistView(bytes);
    var patched = 0;
    for (var i = 0; i < bytes.length - 46; i++) {
      final isCentralHeader = data.getUint32(i, Endian.little) == 0x02014b50;
      if (isCentralHeader &&
          data.getUint32(i + 24, Endian.little) == realSize) {
        data.setUint32(i + 24, 10, Endian.little);
        patched++;
      }
    }
    expect(patched, 1);
    file.writeAsBytesSync(bytes);

    expect(() => unpack('a.sbn2'), throwsKind(.tooLarge));
    final unpacked = File('${folders.root.path}/unpacked/0.unpacked');
    expect(unpacked.lengthSync(), lessThan(10));
  });

  test('compares notes by their contents and assets', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('a.sbn2.0', [2]);
    await folders.createZip();
    final existing = ['${folders.notes.path}/a.sbn2'];
    String? identical() => unpack('a.sbn2', existing: existing).identicalTo;

    expect(identical(), existing.single);
    folders.writeNote('a.sbn2.0', [3]);
    expect(identical(), isNull);
    folders.writeNote('a.sbn2.0', [2]);
    expect(identical(), isNotNull);
    folders.writeNote('a.sbn2.1', [2]);
    expect(identical(), isNull);
  });
}
