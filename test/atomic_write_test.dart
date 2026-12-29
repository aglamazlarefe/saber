import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/file_replacer.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Contents that can't be read to the end, so that writing them fails after
/// the file was opened.
class _BrokenBytes extends ListBase<int> {
  @override
  var length = 1000;

  @override
  int operator [](int index) =>
      index < 500 ? 7 : throw const FileSystemException('No space left');

  @override
  void operator []=(int index, int value) => throw UnsupportedError('');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  late Directory tempDir;
  late String root;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('saber-atomic-test');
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
    FileReplacer.debugBeforeRename = null;
    tempDir.deleteSync(recursive: true);
  });

  File file(String path) => File('$root$path');
  List<int> read(String path) => file(path).readAsBytesSync();
  Future<void> write(String path, List<int> bytes, {DateTime? lastModified}) =>
      FileManager.writeFile(
        path,
        bytes,
        awaitWrite: true,
        lastModified: lastModified,
      );

  /// The files (not folders) directly in the trash folder.
  List<String> temporaryFiles() {
    final trash = Directory('$root${TrashManager.rootPath}');
    if (!trash.existsSync()) return [];
    return [
      for (final entity in trash.listSync())
        if (entity is File) entity.path,
    ];
  }

  /// Makes writes of [path] wait before they replace the file.
  /// Returns what is called when the first one got there, and to continue.
  (Future<void>, void Function()) pauseBeforeRename(String path) {
    final reached = Completer<void>();
    final resume = Completer<void>();
    FileReplacer.debugBeforeRename = (temp, target) async {
      if (target.path != file(path).path) return;
      if (!reached.isCompleted) reached.complete();
      await resume.future;
    };
    return (reached.future, resume.complete);
  }

  group('A failed write', () {
    test('keeps the old contents', () async {
      await write('/note.sbn2', [1, 2, 3]);
      await expectLater(
        write('/note.sbn2', _BrokenBytes()),
        throwsA(isA<FileSystemException>()),
      );
      expect(read('/note.sbn2'), [1, 2, 3]);
      expect(temporaryFiles(), isEmpty);

      await write('/note.sbn2', [4]);
      expect(read('/note.sbn2'), [4]);
    });

    test('of a new note leaves nothing', () async {
      await expectLater(
        write('/note.sbn2', _BrokenBytes()),
        throwsA(isA<FileSystemException>()),
      );
      expect(file('/note.sbn2').existsSync(), false);
      expect(FileManager.doesFileExist('/note.sbn2'), false);
    });

    test('keeps the note in the old format', () async {
      file('/note.sbn').writeAsBytesSync([1]);
      await expectLater(
        write('/note.sbn2', _BrokenBytes()),
        throwsA(isA<FileSystemException>()),
      );
      expect(read('/note.sbn'), [1]);
    });

    test('keeps the old contents if the rename fails', () async {
      await write('/note.sbn2', [1]);
      FileReplacer.debugBeforeRename = (_, _) =>
          throw const FileSystemException('rename');
      await expectLater(
        write('/note.sbn2', [2]),
        throwsA(isA<FileSystemException>()),
      );
      expect(read('/note.sbn2'), [1]);
      expect(temporaryFiles(), isEmpty);
    });

    test('is reported if the folder cannot be created', () async {
      file('/folder').writeAsBytesSync([1]);
      for (final awaitWrite in [true, false]) {
        await expectLater(
          FileManager.writeFile('/folder/a.sbn2', [1], awaitWrite: awaitWrite),
          throwsA(isA<FileSystemException>()),
        );
      }
    });
  });

  test('The old format is deleted once the new file is in place', () async {
    file('/note.sbn').writeAsBytesSync([1]);
    final (reached, resume) = pauseBeforeRename('/note.sbn2');
    final written = write('/note.sbn2', [2]);
    await reached;
    expect(file('/note.sbn').existsSync(), true);
    expect(file('/note.sbn2').existsSync(), false);
    resume();
    await written;
    expect(file('/note.sbn').existsSync(), false);
    expect(read('/note.sbn2'), [2]);
  });

  test('The last modified time is set', () async {
    final time = DateTime(2024, 5, 6, 7, 8, 10);
    await write('/note.sbn2', [1]);
    await write('/note.sbn2', [2], lastModified: time);
    expect(file('/note.sbn2').lastModifiedSync(), time);
  });

  test('awaitWrite: false returns before the file is written', () async {
    final (reached, resume) = pauseBeforeRename('/note.sbn2');
    await FileManager.writeFile('/note.sbn2', [1]);
    await reached;
    expect(file('/note.sbn2').existsSync(), false);
    resume();
    await FileReplacer.waitForWrites(root);
    expect(read('/note.sbn2'), [1]);
  });

  group('Overlapping writes', () {
    test('of one file end with the last contents', () async {
      await Future.wait([
        for (var i = 0; i < 20; i++)
          // The later ones are smaller, so they would finish first
          write('/note.sbn2', Uint8List(400000 - i * 20000)..[0] = i),
      ]);
      final result = read('/note.sbn2');
      expect(result.length, 20000);
      expect(result.first, 19);
      expect(temporaryFiles(), isEmpty);
    });

    test('continue after one that failed', () async {
      final failed = expectLater(
        write('/note.sbn2', _BrokenBytes()),
        throwsA(isA<FileSystemException>()),
      );
      await write('/note.sbn2', [2]);
      await failed;
      expect(read('/note.sbn2'), [2]);
    });

    test('of other files are not delayed', () async {
      final (reached, resume) = pauseBeforeRename('/a.sbn2');
      final written = write('/a.sbn2', [1]);
      await reached;
      await write('/b.sbn2', [2]);
      expect(read('/b.sbn2'), [2]);
      expect(file('/a.sbn2').existsSync(), false);
      resume();
      await written;
    });
  });

  group('While a note is written,', () {
    /// Runs [change] while `/folder/note.sbn2` is replaced by [2].
    Future<void> during(Future<void> Function() change) async {
      await write('/folder/note.sbn2', [1]);
      final (reached, resume) = pauseBeforeRename('/folder/note.sbn2');
      final written = write('/folder/note.sbn2', [2]);
      await reached;
      final changed = change();
      // Long enough for a change that doesn't wait
      await Future<void>.delayed(const Duration(milliseconds: 50));
      resume();
      await Future.wait([written, changed]);
      expect(file('/folder/note.sbn2').existsSync(), false);
    }

    test('deleting it does not bring it back', () async {
      await during(() => FileManager.deleteFile('/folder/note.sbn2'));
    });

    test('deleting it also deletes an asset being written', () async {
      final (reached, resume) = pauseBeforeRename('/note.sbn2.0');
      await write('/note.sbn2', [1]);
      final asset = write('/note.sbn2.0', [2]);
      await reached;
      final delete = FileManager.deleteFile('/note.sbn2');
      await pumpEventQueue();
      resume();
      await asset;
      await delete;
      expect(file('/note.sbn2').existsSync(), false);
      expect(file('/note.sbn2.0').existsSync(), false);
    });

    test('moving it takes the new contents along', () async {
      await during(
        () => FileManager.moveFile('/folder/note.sbn2', '/moved.sbn2'),
      );
      expect(read('/moved.sbn2'), [2]);
    });

    test('renaming the folder takes the new contents along', () async {
      await during(() => FileManager.renameDirectory('/folder', 'other'));
      expect(read('/other/note.sbn2'), [2]);
      expect(Directory('$root/folder').existsSync(), false);
    });

    test('deleting the folder deletes it', () async {
      await during(() => FileManager.deleteDirectory('/folder'));
      expect(Directory('$root/folder').existsSync(), false);
    });

    for (final (name, trash) in [
      ('note', () => TrashManager.trashNotes(['/folder/note'])),
      ('folder', () => TrashManager.trashDirectory('/folder')),
    ]) {
      test('its $name can be moved to the trash', () async {
        await during(trash);
        final item = (await TrashManager.listItems()).single;
        await TrashManager.restore(item.id);
        expect(read('/folder/note.sbn2'), [2]);
      });
    }

    test('its name is not used for another note', () async {
      final (reached, resume) = pauseBeforeRename('/new.sbn2');
      final written = write('/new.sbn2', [1]);
      expect(
        await FileManager.suffixFilePathToMakeItUnique('/new'),
        '/new (2)',
      );
      await reached;
      final source = File('${tempDir.path}/source')..writeAsBytesSync([9]);
      await expectLater(
        FileManager.addFile(source, '/new.sbn2'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await FileManager.getRecentlyAccessed(), ['/new']);
      resume();
      await written;
      expect(read('/new.sbn2'), [1]);
    });
  });

  group('Temporary files', () {
    test('are hidden', () async {
      await write('/a.sbn2', [1]);
      final events = <String>[];
      final subscription = FileManager.fileWriteStream.stream.listen(
        (event) => events.add(event.filePath),
      );
      addTearDown(subscription.cancel);

      final (reached, resume) = pauseBeforeRename('/a.sbn2');
      final written = write('/a.sbn2', [2]);
      await reached;
      final temp = temporaryFiles().single.substring(root.length);
      FileManager.broadcastFileWrite(.write, temp);

      expect(TrashManager.isTrashPath(temp), true);
      expect(
        await FileManager.getAllFiles(
          includeExtensions: true,
          includeAssets: true,
        ),
        ['/a.sbn2'],
      );
      final children = await FileManager.getChildrenOfDirectory(
        '/',
        includeExtensions: true,
        includeAssets: true,
      );
      expect(children!.files, ['a.sbn2']);
      expect(children.directories, isEmpty);
      expect(await TrashManager.listItems(), isEmpty);
      expect(TrashManager.hasItems, false);

      resume();
      await written;
      await Future<void>.delayed(Duration.zero);
      expect(events, ['/a']);
    });

    test('are next to the note if it is on another file system', () async {
      await write('/folder/note.sbn2', [1]);
      final temps = <String>[];
      FileReplacer.debugBeforeRename = (temp, target) async {
        temps.add(temp.path);
        if (temps.length > 1) return;
        throw FileSystemException(
          'rename',
          temp.path,
          OSError('', Platform.isWindows ? 17 : 18),
        );
      };
      await write('/folder/note.sbn2', [2]);
      expect(read('/folder/note.sbn2'), [2]);
      expect(File(temps.last).parent.path, '$root/folder');
      expect(TrashManager.isTrashPath(temps.last.substring(root.length)), true);
      expect(Directory('$root/folder').listSync(), hasLength(1));
      expect(temporaryFiles(), isEmpty);
    });

    test('replace a file once nothing reads it anymore', () async {
      await write('/note.sbn2', [1]);
      final reader = file('/note.sbn2').openSync();
      final written = write('/note.sbn2', [2]);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      reader.closeSync();
      await written;
      expect(read('/note.sbn2'), [2]);
    });

    test('left by a killed app are deleted, but not the trash', () async {
      await write('/note.sbn2', [1]);
      await TrashManager.trashNotes(['/note']);
      const trash = '${TrashManager.rootPath}/';
      final leftover = file('${trash}x${FileReplacer.tempSuffix}')
        ..writeAsBytesSync([1])
        // Downloads have the time of the server
        ..setLastModifiedSync(DateTime(2024));
      final other = file('${trash}note.sbn2.tmp')..writeAsBytesSync([1]);
      final unknown = file('${trash}note.sbn2')..writeAsBytesSync([1]);

      // It could belong to another process
      await TrashManager.cleanUpAtStartup();
      expect(leftover.existsSync(), true);

      await TrashManager.cleanUpAtStartup(
        now: DateTime.now().add(const Duration(days: 2)),
      );
      expect(leftover.existsSync(), false);
      expect(other.existsSync(), false);
      expect(unknown.existsSync(), true);

      final item = (await TrashManager.listItems()).single;
      await TrashManager.restore(item.id);
      expect(read('/note.sbn2'), [1]);
    });
  });
}
