import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/file_manager/note_compressor.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/note_usage.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  final plain = File('test/demo_notes/Golden ratio.sbn2').readAsBytesSync();
  final old = DateTime(2020, 1, 2, 3, 4, 5, 678);

  late Directory dir;
  late DateTime now;
  late NoteCompressor compressor;

  File fileOf(String notePath) => File('${dir.path}$notePath.sbn2');
  File temp() => File('${dir.path}/.saber_trash/${NoteCompressor.tempName}');

  File write(String notePath, {List<int>? bytes, DateTime? modified}) =>
      fileOf(notePath)
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes ?? plain)
        ..setLastModifiedSync(modified ?? old);

  bool isCompressed(String notePath) =>
      NoteCompression.isCompressed(fileOf(notePath).readAsBytesSync());

  void expectUntouched(String notePath, [Uint8List? bytes]) {
    expect(fileOf(notePath).readAsBytesSync(), bytes ?? plain);
    expect(temp().existsSync(), isFalse);
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('note_compressor_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    now = DateTime(2026, 12, 29, 12);
    compressor = NoteCompressor(now: () => now);
    stows.compressOldNotes.value = true;
    stows.lastNoteCompression.value = 0;
    stows.noteOpenedDays.value = {};
    stows.noteUsageSince.value = NoteUsage.dayOf(DateTime(2026, 10));
    stows.recentFiles.value = [];
  });
  tearDown(() {
    NoteCompressor.debugBeforeReplace = null;
    OpenNotes.instance.clearForTest();
    dir.deleteSync(recursive: true);
  });

  test('replaces only the contents, without telling anyone', () async {
    write('/klasör/a');
    File('${fileOf('/klasör/a').path}.p').writeAsBytesSync([1]);
    File('${fileOf('/klasör/a').path}.0').writeAsBytesSync(plain);
    final events = <FileOperation>[];
    final subscription = FileManager.fileWriteStream.stream.listen(events.add);
    addTearDown(subscription.cancel);
    final index = await NoteIndex.scan();

    expect(await compressor.run(), 1);
    final file = fileOf('/klasör/a');
    expect(isCompressed('/klasör/a'), isTrue);
    expect(NoteCompression.decode(file.readAsBytesSync()), plain);
    expect(file.statSync().modified, old);
    expect(file.lengthSync(), lessThan(plain.length * 0.9));
    expect(File('${file.path}.p').readAsBytesSync(), [1]);
    expect(File('${file.path}.0').readAsBytesSync(), plain);
    expect(temp().existsSync(), isFalse);

    expect(events, isEmpty);
    expect(await NoteIndex.scan(), index);
    expect(stows.recentFiles.value, isEmpty);
    expect(stows.noteOpenedDays.value, isEmpty);
    expect(NoteCompressor.isOwnChange(file.path), isTrue);
    write('/klasör/a', modified: now);
    expect(NoteCompressor.isOwnChange(file.path), isFalse);
  });

  test(
    'notes count from the first day, not from their modified time',
    () async {
      stows.noteUsageSince.value = 0;
      write('/a');
      final today = NoteUsage.dayOf(now);
      expect(await compressor.run(), 0);
      expect(stows.noteUsageSince.value, today);

      now = now.add(const Duration(days: 29));
      expect(await compressor.run(), 0);
      expectUntouched('/a');
      expect(stows.noteUsageSince.value, today);

      now = now.add(const Duration(days: 1));
      expect(await compressor.run(), 1);
    },
  );

  test('skips notes that were opened, changed or created lately', () async {
    write('/opened');
    write('/opened long ago');
    write('/changed', modified: now.subtract(const Duration(days: 20)));
    write('/.saber_trash/1/files/deleted');
    write('/old format').renameSync('${dir.path}/old format.sbn');
    await NoteUsage.markOpened(
      '/opened',
      now: now.subtract(const Duration(days: 29)),
    );
    stows.noteOpenedDays.value = {
      ...stows.noteOpenedDays.value,
      '/opened long ago': NoteUsage.dayOf(now) - 30,
    };
    expect(await compressor.run(), 1);
    expect(isCompressed('/opened long ago'), isTrue);
    expectUntouched('/opened');
    expectUntouched('/changed');
    expectUntouched('/.saber_trash/1/files/deleted');
  });

  test('runs once a day, and not if it is turned off', () async {
    write('/a');
    stows.compressOldNotes.value = false;
    expect(await compressor.run(), 0);
    stows.compressOldNotes.value = true;
    expect(await compressor.run(), 1);
    write('/b');
    expect(await compressor.run(), 0);
    expectUntouched('/b');
    now = now.add(const Duration(days: 1));
    expect(await compressor.run(), 1);
  });

  test('leaves odd files alone, and does not retry them every day', () async {
    final cutOff = plain.sublist(0, plain.length - 1);
    final random = Uint8List.fromList([
      for (var i = 0, x = 1; i < 20000; i++)
        (x = (x * 1103515245 + 12345) & 0x7fffffff) >> 16 & 0xff,
    ]);
    final incompressible = Uint8List.fromList([...random, 0]);
    ByteData.sublistView(incompressible)
        .setInt32(0, incompressible.length, Endian.little);
    incompressible[4] = 5;
    final broken = NoteCompression.encode(plain);
    broken[broken.length ~/ 2] ^= 0xff;

    write('/cut off', bytes: cutOff);
    write('/incompressible', bytes: incompressible);
    write('/broken', bytes: broken);
    expect(await compressor.run(), 0);
    expectUntouched('/cut off', cutOff);
    expectUntouched('/incompressible', incompressible);
    expectUntouched('/broken', broken);
    expect(
      stows.noteOpenedDays.value.keys,
      unorderedEquals(['/cut off', '/incompressible']),
    );
  });

  group('A note is not touched', () {
    Future<void> expectSkipped(void Function() before) async {
      write('/a');
      NoteCompressor.debugBeforeReplace = (_) => before();
      expect(await compressor.run(), 0);
      expect(temp().existsSync(), isFalse);
    }

    test('if it changed meanwhile', () async {
      final changed = Uint8List.fromList(plain)..[100] ^= 1;
      await expectSkipped(() => write('/a', bytes: changed, modified: now));
      expectUntouched('/a', changed);
    });

    test('if it was deleted meanwhile', () async {
      await expectSkipped(() => fileOf('/a').deleteSync());
      expect(fileOf('/a').existsSync(), isFalse);
    });

    test('if it was opened meanwhile', () async {
      await expectSkipped(() => OpenNotes.instance.open('/a'));
      expectUntouched('/a');
    });

    test('if an editor was opened meanwhile', () async {
      await expectSkipped(compressor.editorOpened);
      expectUntouched('/a');
      compressor.editorClosed();
    });

    test('while something is being saved', () async {
      final saving = Completer<void>();
      await expectSkipped(
        () => unawaited(FileManager.trackChange(() => saving.future)),
      );
      expectUntouched('/a');
      expect(FileManager.changesInProgress, 1);
      saving.complete();
      await pumpEventQueue();
      expect(FileManager.changesInProgress, 0);
    });

    test('if it was open from the start', () async {
      write('/a');
      write('/b');
      OpenNotes.instance.open('/a');
      expect(await compressor.run(), 1);
      expectUntouched('/a');
    });
  });

  test('a copy left by a crash is replaced', () async {
    write('/a');
    temp()
      ..createSync(recursive: true)
      ..writeAsStringSync('half a note');
    expect(TrashManager.hasItems, isFalse);
    expect(await compressor.run(), 1);
    expect(temp().existsSync(), isFalse);
    expect(NoteCompression.decode(fileOf('/a').readAsBytesSync()), plain);
  });

  test('a copy that cannot be written leaves the note alone', () async {
    write('/a');
    // A folder in its place
    Directory(temp().path).createSync(recursive: true);
    File('${temp().path}/x').createSync();
    await compressor.run().catchError((Object _) => 0);
    expect(fileOf('/a').readAsBytesSync(), plain);
  });

  test('saving writes the plain form again', () async {
    write('/a');
    await compressor.run();
    await FileManager.writeFile('/a.sbn2', plain, awaitWrite: true);
    expectUntouched('/a');
    now = DateTime.now().add(const Duration(days: 1));
    await compressor.run();
    expectUntouched('/a');
  });

  test('the day follows the note', () async {
    write('/a');
    write('/klasör/b');
    write('/c');
    await NoteUsage.markOpened('/a', now: now);
    await NoteUsage.markOpened('/klasör/b', now: now);
    await NoteUsage.markOpened('/c', now: now);
    final day = NoteUsage.dayOf(now);

    await FileManager.moveFile('/a.sbn2', '/d.sbn2');
    await FileManager.renameDirectory('/klasör', 'yeni');
    await FileManager.deleteFile('/c.sbn2');
    await pumpEventQueue();
    expect(stows.noteOpenedDays.value, {'/d': day, '/yeni/b': day});

    // A note that was never opened doesn't get the day of another one
    write('/e');
    fileOf('/d').deleteSync();
    await FileManager.moveFile('/e.sbn2', '/d.sbn2');
    await pumpEventQueue();
    expect(stows.noteOpenedDays.value, {'/yeni/b': day});

    await TrashManager.trashNotes(['/yeni/b']);
    await pumpEventQueue();
    expect(stows.noteOpenedDays.value, isEmpty);
    final item = (await TrashManager.listItems()).single;
    await TrashManager.restore(item.id);
    now = DateTime.now();
    fileOf('/d').deleteSync();
    expect(await compressor.run(), 0);
    expectUntouched('/yeni/b');
  });

  test('only a month of days is stored, each written once', () async {
    var writes = 0;
    void onWrite() => writes++;
    stows.noteOpenedDays.addListener(onWrite);
    addTearDown(() => stows.noteOpenedDays.removeListener(onWrite));
    for (var i = 0; i < 5; i++) await NoteUsage.markOpened('/a', now: now);
    expect(writes, 1);
    await NoteUsage.markOpened('/b', now: now.add(const Duration(days: 30)));
    expect(stows.noteOpenedDays.value.keys, ['/b']);
  });

  testWidgets('waits for a calm time', (tester) async {
    final compressor = NoteCompressor(now: () => now);
    stows.lastNoteCompression.value = 0;
    await compressor.start();
    addTearDown(compressor.dispose);
    expect(compressor.isScheduled, isTrue);

    compressor.editorOpened();
    expect(compressor.isScheduled, isFalse);
    compressor.editorClosed();
    expect(compressor.isScheduled, isTrue);

    for (final state in <AppLifecycleState>[.inactive, .hidden]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(compressor.isScheduled, isFalse);
    for (final state in <AppLifecycleState>[.inactive, .resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(compressor.isScheduled, isTrue);

    stows.compressOldNotes.value = false;
    expect(compressor.isScheduled, isFalse);
    stows.compressOldNotes.value = true;
    expect(compressor.isScheduled, isTrue);

    // Nothing is scheduled again once it was done today
    compressor.stop();
    stows.lastNoteCompression.value = NoteUsage.dayOf(now);
    compressor
      ..editorOpened()
      ..editorClosed();
    expect(compressor.isScheduled, isFalse);
  });

  test('the file system reports nothing new', () async {
    // Paths in events are only made relative with forward slashes
    await FileManager.init(
      documentsDirectory: dir.path.replaceAll('\\', '/'),
      shouldWatchRootDirectory: false,
    );
    write('/a');
    await FileManager.watchRootDirectory();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final events = <String>[];
    final subscription = FileManager.fileWriteStream.stream.listen(
      (event) => events.add(event.filePath),
    );
    addTearDown(subscription.cancel);
    expect(await compressor.run(), 1);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(events, isEmpty);
    write('/a', modified: now);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(events, contains('/a'));
  });
}
