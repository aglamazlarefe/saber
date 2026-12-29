import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late Directory dir;

  Future<void> save(String path, {int assets = 0}) => Future.wait([
    FileManager.writeFile('$path.sbn2', [1], awaitWrite: true),
    for (var i = 0; i < assets; i++)
      FileManager.writeFile('$path.sbn2.$i', [1], awaitWrite: true),
  ]);

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 200));

  Iterable<String> notes() => NoteIndex.notes.value!.keys;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('saber_note_index_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    await save('/a');
    await save('/folder/b');
    NoteIndex.watch();
    await settle();
    expect(notes(), unorderedEquals(['/a', '/folder/b']));
    NoteIndex.debugScans = 0;
  });

  tearDown(() async {
    await settle();
    await dir.delete(recursive: true);
  });

  test('saving, adding or moving a note does not list all notes', () async {
    final before = NoteIndex.notes.value!['/a']!;
    // file times may only have a resolution of a second
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await save('/a', assets: 5);
    await settle();
    expect(NoteIndex.notes.value!['/a']!.isAfter(before), isTrue);

    await save('/folder/c');
    await settle();
    expect(notes(), unorderedEquals(['/a', '/folder/b', '/folder/c']));

    await FileManager.moveFile('/a.sbn2', '/folder/d.sbn2');
    await TrashManager.trashNotes(['/folder/c']);
    await settle();
    expect(notes(), unorderedEquals(['/folder/b', '/folder/d']));
    expect(NoteIndex.debugScans, 0);
  });

  test('renaming a folder updates its notes', () async {
    await FileManager.renameDirectory('/folder', 'new');
    await settle();
    expect(notes(), unorderedEquals(['/a', '/new/b']));
  });

  test('a folder that appeared by itself is listed', () async {
    final file = File('${dir.path}/other/x.sbn2');
    await file.create(recursive: true);
    FileManager.broadcastFileWrite(FileOperationType.write, '/other');
    await settle();
    expect(notes(), unorderedEquals(['/a', '/folder/b', '/other/x']));
    expect(NoteIndex.debugScans, 1);
  });

  test('an unchanged note does not notify', () async {
    var changes = 0;
    void onChange() => changes++;
    NoteIndex.notes.addListener(onChange);
    addTearDown(() => NoteIndex.notes.removeListener(onChange));
    FileManager.broadcastFileWrite(FileOperationType.write, '/a.sbn2');
    await settle();
    expect(changes, 0);
  });
}
