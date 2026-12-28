import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/backup_restorer.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';

import '../utils/test_mock_channel_handlers.dart';
import 'backup_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late BackupTestFolders folders;
  late BackupRestorer restorer;

  setUp(() async {
    folders = BackupTestFolders();
    await FileManager.init(
      documentsDirectory: folders.notes.path,
      shouldWatchRootDirectory: false,
    );
    stows.recentFiles.value = [];
    restorer = BackupRestorer(
      BackupManager(folder: folders.backups, remote: FakeRemoteStore()),
    );
  });
  tearDown(() {
    BackupRestorer.debugBeforeAdd = null;
    OpenNotes.instance.clearForTest();
    folders.delete();
  });

  Future<RestoreReport> restore({
    bool Function(BackupNote note)? where,
    BackupLimits limits = const BackupLimits(),
  }) async {
    final notes = readBackup(folders.zipPath).notes;
    final report = await restorer.restore(
      File(folders.zipPath),
      notes.where(where ?? (_) => true).toList(),
      limits: limits,
    );
    return report!;
  }

  void deleteNotes() {
    folders.notes
      ..deleteSync(recursive: true)
      ..createSync();
  }

  test('restores deleted notes with their assets and folders', () async {
    final files = {
      'a.sbn2': [1],
      'a.sbn2.0': [2],
      'a.sbn2.1': [3],
      'x/y/b.sbn2': [4],
      'old.sbn': [5],
    };
    files.forEach(folders.writeNote);
    await folders.createZip();
    deleteNotes();
    stows.fileSyncAlreadyDeleted.value = {'/a.sbn2'};

    final report = await restore();
    expect(report.restored, unorderedEquals(['a', 'x/y/b', 'old']));
    expect(report.failed, isEmpty);
    expect(folders.noteFiles, unorderedEquals(files.keys));
    files.forEach((name, bytes) => expect(folders.readNote(name), bytes));

    expect(stows.recentFiles.value, contains('/a.sbn2'));
    expect(stows.recentFiles.value, isNot(contains('/a.sbn2.0')));
    // or else sync would think that the deletion is newer
    expect(stows.fileSyncAlreadyDeleted.value, isEmpty);
  });

  test('restores only the selected notes', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('b.sbn2', [2]);
    await folders.createZip();
    deleteNotes();
    await restore(where: (note) => note.path == 'b');
    expect(folders.noteFiles, ['b.sbn2']);
  });

  test('skips identical notes and never overwrites others', () async {
    folders
      ..writeNote('same.sbn2', [1])
      ..writeNote('a.sbn2', [1])
      ..writeNote('a.sbn2.0', [1]);
    await folders.createZip();
    folders.writeNote('a.sbn2', [2]);

    final report = await restore();
    expect(report.identical, ['same']);
    expect(report.renamed, {'a': 'a (2)'});
    expect(report.restored, isEmpty);
    expect(folders.readNote('a.sbn2'), [2]);
    expect(folders.readNote('a (2).sbn2'), [1]);
    expect(folders.readNote('a (2).sbn2.0'), [1]);

    // Restoring again finds the copy which was restored before
    final before = folders.noteFiles;
    final again = await restore();
    expect(again.identical, unorderedEquals(['same', 'a']));
    expect(folders.noteFiles, before);
  });

  test('avoids the names of other formats and leftover assets', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('b.sbn2', [1]);
    await folders.createZip();
    deleteNotes();
    folders
      ..writeNote('a.sbn', [9])
      ..writeNote('B.sbn2.0', [9]);

    final report = await restore();
    expect(report.renamed, {'a': 'a (2)', 'b': 'b (2)'});
    expect(folders.readNote('a.sbn'), [9]);
    expect(folders.readNote('B.sbn2.0'), [9]);
  });

  test('avoids a new note which is open but not saved yet', () async {
    folders.writeNote('a.sbn2', [1]);
    await folders.createZip();
    deleteNotes();
    OpenNotes.instance.open('/a');
    expect((await restore()).renamed, {'a': 'a (2)'});
  });

  test('a different whiteboard becomes a visible note', () async {
    folders.writeNote('_whiteboard.sbn2', [1]);
    await folders.createZip();
    folders.writeNote('_whiteboard.sbn2', [2]);
    await restore();
    expect(folders.readNote('_whiteboard.sbn2'), [2]);
    expect(folders.readNote('${t.home.titles.whiteboard}.sbn2'), [1]);
  });

  test('a failure midway leaves only complete notes', () async {
    for (final name in ['a', 'b', 'c']) {
      folders
        ..writeNote('$name.sbn2', [1])
        ..writeNote('$name.sbn2.0', [1])
        ..writeNote('$name.sbn2.1', [1]);
    }
    await folders.createZip();
    deleteNotes();

    final added = <String>[];
    BackupRestorer.debugBeforeAdd = (path) async {
      if (path == '/b.sbn2') throw const FileSystemException('Test');
      added.add(path);
    };
    final report = await restore();
    expect(report.restored, ['a', 'c']);
    expect(report.failed, {'b': BackupErrorKind.other});
    expect(folders.noteFiles.where((name) => name.startsWith('b')), isEmpty);
    // the main file is always last
    expect(added.take(3), ['/a.sbn2.1', '/a.sbn2.0', '/a.sbn2']);
  });

  test('a damaged note does not affect the others', () async {
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('a.sbn2.0', List.generate(5000, (i) => i % 251))
      ..writeNote('b.sbn2', [1]);
    await folders.createZip();
    deleteNotes();
    final file = File(folders.zipPath);
    final bytes = file.readAsBytesSync();
    bytes[2000] ^= 0xff;
    file.writeAsBytesSync(bytes);

    final report = await restore();
    expect(report.failed, {'a': BackupErrorKind.damaged});
    expect(folders.noteFiles, ['b.sbn2']);
  });

  test('stops at the size limit', () async {
    folders
      ..writeNote('a.sbn2', List.filled(100, 1))
      ..writeNote('b.sbn2', List.filled(100, 1));
    await folders.createZip();
    deleteNotes();
    final report = await restore(
      limits: const BackupLimits(maxTotalBytes: 150),
    );
    expect(report.restored, ['a']);
    expect(report.failed, {'b': BackupErrorKind.tooLarge});
  });

  test('FileManager.addFile never replaces a file', () async {
    folders.writeNote('a.sbn2', [1]);
    final source = File('${folders.root.path}/source')..writeAsBytesSync([2]);
    await expectLater(
      FileManager.addFile(source, '/a.sbn2'),
      throwsA(isA<FileSystemException>()),
    );
    expect(folders.readNote('a.sbn2'), [1]);
    expect(source.existsSync(), isTrue);
  });
}
