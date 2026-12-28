import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  group('TrashManager', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupMockPathProvider();
    setupMockFlutterSecureStorage();
    FlavorConfig.setup();

    late Directory tempDir;
    late String root;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('saber-trash-test');
      root = '${tempDir.path}/docs';
      Directory(root).createSync();
      await FileManager.init(
        documentsDirectory: root,
        shouldWatchRootDirectory: false,
      );
      await stows.recentFiles.waitUntilRead();
      stows.recentFiles.value = [];
    });

    tearDown(() {
      TrashManager.debugBeforeRename = null;
      tempDir.deleteSync(recursive: true);
    });

    void write(String path, [String? content]) {
      final file = File('$root$path')..createSync(recursive: true);
      file.writeAsStringSync(content ?? 'content of $path');
    }

    String read(String path) => File('$root$path').readAsStringSync();
    bool exists(String path) => File('$root$path').existsSync();

    void writeNote(String path) {
      write('$path.sbn2');
      write('$path.sbn2.0');
      write('$path.sbn2.p');
    }

    void expectNote(String path, {String? originalPath}) {
      final original = originalPath ?? path;
      for (final suffix in ['.sbn2', '.sbn2.0', '.sbn2.p']) {
        expect(read('$path$suffix'), 'content of $original$suffix');
      }
    }

    void expectNoNote(String path) {
      for (final suffix in ['.sbn2', '.sbn2.0', '.sbn2.p']) {
        expect(exists('$path$suffix'), false, reason: '$path$suffix');
      }
    }

    Directory itemDir(TrashItem item) =>
        Directory('$root${TrashManager.rootPath}/${item.id}');
    File metadata(TrashItem item) => File('${itemDir(item).path}/trash.json');

    test('trash and restore a note with assets and preview', () async {
      writeNote('/folder/note');

      await TrashManager.trashNotes(['/folder/note']);
      expectNoNote('/folder/note');

      final item = (await TrashManager.listItems()).single;
      expect(item.name, 'note');
      expect(item.parentFolder, '/folder/');
      expect(item.previewFile, isNotNull);
      expect(item.daysLeft(), 15);
      expect(TrashManager.hasItems, true);

      // the folder is recreated if needed
      Directory('$root/folder').deleteSync(recursive: true);

      expect(await TrashManager.restore(item.id), '/folder/note.sbn2');
      expectNote('/folder/note');
      expect(await TrashManager.listItems(), isEmpty);
      expect(TrashManager.hasItems, false);
      expect(itemDir(item).existsSync(), false);
    });

    test('trash and restore a folder', () async {
      writeNote('/folder/a');
      write('/folder/sub/b.sbn');
      write('/folder/sub/b.sbn.0');
      write('/folder/stray.txt');

      await TrashManager.trashDirectory('/folder');
      expect(Directory('$root/folder').existsSync(), false);

      final items = await TrashManager.listItems();
      expect(items, hasLength(3));
      for (final item in items) {
        await TrashManager.restore(item.id);
      }

      expectNote('/folder/a');
      expect(read('/folder/sub/b.sbn'), 'content of /folder/sub/b.sbn');
      expect(read('/folder/sub/b.sbn.0'), 'content of /folder/sub/b.sbn.0');
      expect(read('/folder/stray.txt'), 'content of /folder/stray.txt');
    });

    test('restoring never overwrites a newer note', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note']);
      write('/note.sbn2', 'new note');

      final item = (await TrashManager.listItems()).single;
      expect(await TrashManager.restore(item.id), '/note (2).sbn2');

      expect(read('/note.sbn2'), 'new note');
      expect(exists('/note.sbn2.0'), false);
      expectNote('/note (2)', originalPath: '/note');
    });

    test('restoring avoids assets without a note', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note']);
      write('/note.sbn2.0', 'orphan');

      final item = (await TrashManager.listItems()).single;
      await TrashManager.restore(item.id);

      expect(read('/note.sbn2.0'), 'orphan');
      expectNote('/note (2)', originalPath: '/note');
    });

    test('the same name can be trashed twice', () async {
      write('/note.sbn2', 'first');
      await TrashManager.trashNotes(['/note'], now: DateTime(2026, 1, 1));
      write('/note.sbn2', 'second');
      await TrashManager.trashNotes(['/note'], now: DateTime(2026, 1, 2));

      final items = await TrashManager.listItems();
      expect(items, hasLength(2));
      // newest first
      await TrashManager.restore(items[0].id);
      await TrashManager.restore(items[1].id);

      expect(read('/note.sbn2'), 'second');
      expect(read('/note (2).sbn2'), 'first');
    });

    test('purges after 15 days only', () async {
      final now = DateTime.now();
      writeNote('/recent');
      writeNote('/old');
      await TrashManager.trashNotes([
        '/recent',
      ], now: now.subtract(const Duration(days: 14)));
      await TrashManager.trashNotes([
        '/old',
      ], now: now.subtract(const Duration(days: 16)));

      await TrashManager.purgeExpired(now: now);

      final item = (await TrashManager.listItems()).single;
      expect(item.name, 'recent');
      expect(item.daysLeft(now), 1);
    });

    test('does not purge a deletion time in the future', () async {
      final now = DateTime.now();
      writeNote('/note');
      await TrashManager.trashNotes([
        '/note',
      ], now: now.add(const Duration(days: 100)));

      await TrashManager.cleanUpAtStartup(now: now);

      final item = (await TrashManager.listItems()).single;
      expect(item.daysLeft(now), null);
    });

    test('does not purge without a deletion time', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note'], now: DateTime(2026, 1, 1));
      var item = (await TrashManager.listItems()).single;
      metadata(item).writeAsStringSync(
        jsonEncode({'originalPath': '/note.sbn2', 'deletedAt': 'yesterday'}),
      );

      await TrashManager.cleanUpAtStartup(now: DateTime(2030));

      item = (await TrashManager.listItems()).single;
      expect(item.hasMetadata, true);
      expect(item.daysLeft(), null);
    });

    for (final broken in [true, false]) {
      final description = broken ? 'broken' : 'missing';
      test('recovers items with $description metadata', () async {
        writeNote('/folder/note');
        await TrashManager.trashNotes([
          '/folder/note',
        ], now: DateTime(2026, 1, 1));
        var item = (await TrashManager.listItems()).single;
        if (broken) {
          metadata(item).writeAsStringSync('{not json');
        } else {
          metadata(item).deleteSync();
        }

        await TrashManager.cleanUpAtStartup(now: DateTime(2030));

        item = (await TrashManager.listItems()).single;
        expect(item.hasMetadata, false);
        expect(item.name, 'note');

        await TrashManager.restore(item.id);
        expectNote('/note', originalPath: '/folder/note');
      });
    }

    test('is hidden from all listings', () async {
      await FileManager.writeFile(
        '/note.sbn2',
        utf8.encode('note'),
        awaitWrite: true,
        alsoUpload: false,
      );
      expect(stows.recentFiles.value, contains('/note.sbn2'));

      await TrashManager.trashNotes(['/note']);

      final children = await FileManager.getChildrenOfDirectory('/');
      expect(children!.directories, isEmpty);
      expect(children.files, isEmpty);
      expect(
        await FileManager.getAllFiles(
          includeExtensions: true,
          includeAssets: true,
        ),
        isEmpty,
      );
      expect(
        await FileManager.getChildrenOfDirectory(TrashManager.rootPath),
        null,
      );
      expect(await FileManager.getRecentlyAccessed(), isEmpty);
      expect(TrashManager.isTrashPath('/.saber_trash/1/files/a.sbn2'), true);
      expect(TrashManager.isTrashPath(r'\.saber_trash\1'), true);
      expect(TrashManager.isTrashPath('/.saber_trash_2/a.sbn2'), false);
    });

    test('a failed move deletes nothing', () async {
      writeNote('/a');
      writeNote('/b');
      TrashManager.debugBeforeRename = (from, to) async {
        if (from.endsWith('/b.sbn2') && to.contains('.saber_trash')) {
          throw const FileSystemException('simulated');
        }
      };

      await expectLater(
        TrashManager.trashNotes(['/a', '/b']),
        throwsA(isA<FileSystemException>()),
      );

      expectNote('/a');
      expectNote('/b');
      expect(await TrashManager.listItems(), isEmpty);
    });

    test('a failed restore keeps the note in the trash', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note']);
      final item = (await TrashManager.listItems()).single;
      TrashManager.debugBeforeRename = (from, to) async {
        if (from.contains('.saber_trash') && from.endsWith('/note.sbn2')) {
          throw const FileSystemException('simulated');
        }
      };

      await expectLater(
        TrashManager.restore(item.id),
        throwsA(isA<FileSystemException>()),
      );
      expectNoNote('/note');

      TrashManager.debugBeforeRename = null;
      await TrashManager.restore(item.id);
      expectNote('/note');
    });

    test('recovers an interrupted deletion', () async {
      writeNote('/note');
      // The app closed after only the first asset was moved
      final item = '$root${TrashManager.rootPath}/interrupted';
      Directory('$item/files').createSync(recursive: true);
      File('$item/trash.json').writeAsStringSync(
        jsonEncode({
          'originalPath': '/note.sbn2',
          'deletedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      File('$root/note.sbn2.0').renameSync('$item/files/note.sbn2.0');

      await TrashManager.recover();

      expectNote('/note');
      expect(Directory(item).existsSync(), false);
    });

    test('recovers an interrupted restore', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note']);
      var item = (await TrashManager.listItems()).single;

      // The app closed after only the first asset was restored
      final json =
          jsonDecode(metadata(item).readAsStringSync()) as Map<String, dynamic>;
      json['restoringTo'] = {
        for (final suffix in ['.sbn2', '.sbn2.0', '.sbn2.p'])
          'note$suffix': '/note$suffix',
      };
      metadata(item).writeAsStringSync(jsonEncode(json));
      File('${itemDir(item).path}/files/note.sbn2.0')
          .renameSync('$root/note.sbn2.0');

      await TrashManager.recover();

      expectNoNote('/note');
      item = (await TrashManager.listItems()).single;
      expect(item.restoringTo, null);
      await TrashManager.restore(item.id);
      expectNote('/note');
    });

    test('delete forever only removes the chosen item', () async {
      writeNote('/a');
      writeNote('/b');
      await TrashManager.trashNotes(['/a', '/b']);
      final items = await TrashManager.listItems();
      final a = items.firstWhere((item) => item.name == 'a');

      await TrashManager.deleteForever([a.id, '..']);

      expect((await TrashManager.listItems()).single.name, 'b');
    });

    test('the trash name is reserved', () async {
      const name = TrashManager.directoryName;
      expect(FileManager.validateFilename(name), isNotNull);
      expect(FileManager.validateFilename('.Saber_Trash'), isNotNull);
      expect(FileManager.validateFilename('saber_trash'), null);

      await FileManager.createFolder('/$name');
      expect(Directory('$root/$name').existsSync(), false);

      write('/folder/note.sbn2');
      await FileManager.renameDirectory('/folder', name);
      expect(exists('/folder/note.sbn2'), true);
    });

    test('knows which server files were trashed', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note']);
      final before = DateTime.now().subtract(const Duration(hours: 1));
      final after = DateTime.now().add(const Duration(hours: 1));

      expect(TrashManager.isTrashedVersion('/note.sbn2', before), true);
      expect(TrashManager.isTrashedVersion('/note.sbn2.0', before), true);
      expect(TrashManager.isTrashedVersion('/note.sbn2', after), false);
      expect(TrashManager.isTrashedVersion('/other.sbn2', before), false);
    });

    test('moves with the data directory', () async {
      writeNote('/note');
      await TrashManager.trashNotes(['/note']);
      final newRoot = '${tempDir.path}/new';

      await FileManager.moveDirContents(
        oldDir: Directory(root),
        newDir: Directory(newRoot),
      );
      FileManager.documentsDirectory = newRoot;
      root = newRoot;

      final item = (await TrashManager.listItems()).single;
      await TrashManager.restore(item.id);
      expectNote('/note', originalPath: '/note');
    });
  });
}
