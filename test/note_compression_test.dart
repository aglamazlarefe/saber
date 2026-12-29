import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bson/bson.dart';
import 'package:encrypt/encrypt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_restorer.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/first_page_background.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/import/bulk_importer.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/import/import_plan.dart';
import 'package:saber/data/import/note_merger.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/nextcloud/nextcloud_client_extension.dart';
import 'package:saber/data/nextcloud/saber_syncer.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/search/note_text.dart';
import 'package:saber/data/search/note_text_search.dart';

import 'backup/backup_test_utils.dart';
import 'utils/test_mock_channel_handlers.dart';

Uint8List _note(String text, {bool background = false}) => BsonCodec.serialize({
  'v': 19,
  'z': [
    {
      'w': 1000.0,
      'h': 1400.0,
      'q': [
        {'insert': '$text\n'},
      ],
      'i': [
        {'id': 0, 'e': '.png', 'a': 0, 'v': false}
          ..addAll({'x': 1.0, 'y': 2.0, 'w': 30.0, 'h': 40.0}),
      ],
      if (background) 'b': {'id': 1, 'e': '.png', 'a': 0},
    },
  ],
}).byteList;

List<File> _examples() => [
  for (final folder in ['test/demo_notes', 'test/sbn_examples'])
    for (final file in Directory(folder).listSync().whereType<File>())
      if (file.path.endsWith('.sbn2')) file,
];

/// Cut off or changed compressed notes.
Map<String, Uint8List> _damaged(Uint8List plain) {
  final compressed = NoteCompression.encode(plain);
  return {
    'half': compressed.sublist(0, compressed.length ~/ 2),
    'one byte missing': compressed.sublist(0, compressed.length - 1),
    'trailer missing': compressed.sublist(0, compressed.length - 8),
    'only the header': compressed.sublist(0, 10),
    'something added': Uint8List.fromList([...compressed, 1, 2, 3, 4]),
    'changed': Uint8List.fromList(compressed)..[compressed.length ~/ 2] ^= 0xFF,
    'wrong checksum': Uint8List.fromList(compressed)
      ..[compressed.length - 6] ^= 1,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late BackupTestFolders folders;

  setUp(() async {
    folders = BackupTestFolders();
    await FileManager.init(
      documentsDirectory: folders.notes.path,
      shouldWatchRootDirectory: false,
    );
    stows.recentFiles.value = [];
  });
  tearDown(() => folders.delete());

  void compress(String name) {
    final file = File('${folders.notes.path}/$name');
    final modified = file.lastModifiedSync();
    file
      ..writeAsBytesSync(NoteCompression.encode(file.readAsBytesSync()))
      ..setLastModifiedSync(modified);
  }

  group('Format:', () {
    test('all examples are the same after a round trip', () {
      final examples = _examples();
      expect(examples, hasLength(greaterThan(20)));
      var before = 0, after = 0;
      for (final file in examples) {
        final plain = file.readAsBytesSync();
        expect(NoteCompression.isCompressed(plain), isFalse);
        expect(NoteCompression.isPlainNote(plain), isTrue, reason: file.path);
        expect(NoteCompression.decode(plain), same(plain));

        final compressed = NoteCompression.encode(plain);
        expect(NoteCompression.isCompressed(compressed), isTrue);
        expect(NoteCompression.isPlainNote(compressed), isFalse);
        expect(NoteCompression.plainLength(compressed), plain.length);
        expect(NoteCompression.decode(compressed), plain, reason: file.path);
        if (file.path.contains('demo_notes')) {
          before += plain.length;
          after += compressed.length;
        }
      }
      // ignore: avoid_print
      print('demo_notes: $before -> $after bytes');
    });

    test('a plain note whose length looks like gzip is not mistaken', () {
      // 1f 8b 08 00 as a length
      const length = 0x00088b1f;
      final base = BsonCodec.serialize({'v': 19, 't': ''}).byteList.length;
      final plain = BsonCodec.serialize({'v': 19, 't': 'a' * (length - base)})
          .byteList;
      expect(plain.take(4), [0x1f, 0x8b, 0x08, 0x00]);
      expect(NoteCompression.isCompressed(plain), isFalse);
      expect(NoteCompression.decode(plain), same(plain));
      final compressed = NoteCompression.encode(plain);
      expect(NoteCompression.decode(compressed), plain);
    });

    test('damaged notes are refused', () {
      final plain = File('test/demo_notes/Golden ratio.sbn2').readAsBytesSync();
      for (final MapEntry(:key, :value) in _damaged(plain).entries) {
        expect(
          () => NoteCompression.decode(value),
          throwsFormatException,
          reason: key,
        );
        expect(NoteCompression.decodeIfIntact(value), same(value));
      }
    });
  });

  group('Readers:', () {
    test('the editor, and the .sba export is plain', () async {
      FileManager.shouldUseRawFilePath = true;
      addTearDown(() => FileManager.shouldUseRawFilePath = false);
      for (final file in _examples()) {
        final plain = file.readAsBytesSync();
        Future<Map<String, dynamic>> load(
          Uint8List bytes, {
          bool alwaysUseIsolate = false,
        }) async {
          final coreInfo = await EditorCoreInfo.loadFromFileContents(
            bsonBytes: bytes,
            path: file.absolute.path.replaceAll('.sbn2', ''),
            onlyFirstPage: false,
          );
          addTearDown(coreInfo.dispose);
          return coreInfo.toJson().$1;
        }

        expect(
          jsonEncode(
            await load(NoteCompression.encode(plain)),
            toEncodable: (value) => '$value',
          ),
          jsonEncode(await load(plain), toEncodable: (value) => '$value'),
          reason: file.path,
        );
      }

      FileManager.shouldUseRawFilePath = false;
      folders.writeNote('a.sbn2', _note('merhaba'));
      compress('a.sbn2');
      final coreInfo = await EditorCoreInfo.loadFromFilePath('/a');
      addTearDown(coreInfo.dispose);
      expect(coreInfo.readOnly, isFalse);
      final (bson, _) = coreInfo.saveToBinary(currentPageIndex: null);
      expect(NoteCompression.isPlainNote(bson), isTrue);
    });

    test('a damaged note is not opened as an empty one', () async {
      for (final bytes in _damaged(_note('merhaba ' * 100)).values) {
        folders.writeNote('a.sbn2', bytes);
        // Read-only in release mode, like any other damaged note
        await expectLater(
          EditorCoreInfo.loadFromFilePath('/a'),
          throwsA(anything),
        );
        expect(folders.readNote('a.sbn2'), bytes);
      }
    });

    test('covers', () {
      final notes = {
        for (final file in _examples()) file.path: file.readAsBytesSync(),
        'with': _note('a', background: true),
        'without': _note('a'),
      };
      for (final MapEntry(key: name, value: plain) in notes.entries) {
        final file = folders.writeNote('a.sbn2', plain);
        final background = firstPageHasBackgroundImage(file);
        final images = readFirstPageImages(file);
        compress('a.sbn2');
        expect(firstPageHasBackgroundImage(file), background, reason: name);
        final compressedImages = readFirstPageImages(file);
        expect(compressedImages?.pageWidth, images?.pageWidth, reason: name);
        expect(compressedImages?.images, images?.images, reason: name);
        if (name == 'with') expect(background, isTrue);
        if (name == 'without') expect(images!.images, hasLength(1));
      }
      for (final bytes in _damaged(_note('merhaba ' * 100)).values) {
        firstPageHasBackgroundImage(folders.writeNote('a.sbn2', bytes));
        readFirstPageImages(folders.writeNote('a.sbn2', bytes));
      }
    });

    test('the text for the AI connection keeps its cache', () async {
      folders.writeNote('a.sbn2', _note('merhaba dünya'));
      final cache = Directory('${folders.root.path}/cache');
      final text = McpNoteText(cacheDirectory: cache.path);
      expect((await text.read('/a'))!.single.text, contains('merhaba dünya'));
      compress('a.sbn2');
      expect((await text.read('/a'))!.single.text, contains('merhaba dünya'));
      expect(cache.listSync(), hasLength(1));

      await text.clear();
      expect((await text.read('/a'))!.single.text, contains('merhaba dünya'));

      folders.writeNote('a.sbn2', _damaged(_note('merhaba ' * 99))['half']!);
      await expectLater(text.read('/a'), throwsA(isA<McpNoteUnreadable>()));
    });

    test('search reads compressed notes, but not again', () async {
      final index = Directory('${folders.root.path}/index');
      final search = NoteTextSearch(directory: () async => index.path);
      Future<List<bool>> find(String query) async {
        final reading = <bool>[];
        List<NoteTextResult>? results;
        await search.search(
          query,
          notes: {'/a': DateTime(2026)},
          isCancelled: () => false,
          onProgress: (progress) {
            reading.add(progress.isReading);
            results = progress.results;
          },
        );
        expect(results, hasLength(1));
        return reading;
      }

      folders.writeNote('a.sbn2', _note('merhaba dünya'));
      expect(await find('dünya'), contains(true));
      compress('a.sbn2');
      expect(await find('dünya'), isNot(contains(true)));

      index.deleteSync(recursive: true);
      expect(await find('dünya'), contains(true));
      expect(
        parseNotePages(NoteCompression.encode(_note('b'))).single.text,
        'b',
      );
    });

    test('merging leaves the notes as they are', () async {
      for (final name in ['a', 'b']) {
        folders
          ..writeNote('$name.sbn2', _note('not $name'))
          ..writeNote('$name.sbn2.0', [1, 2, 3]);
        compress('$name.sbn2');
      }
      final before = folders.readNote('a.sbn2');
      final path = await mergeNotes(['/a', '/b'], '/c');
      expect(folders.readNote('a.sbn2'), before);
      final merged = folders.readNote('${path.substring(1)}.sbn2');
      expect(
        [
          for (final page in parseNotePages(Uint8List.fromList(merged)))
            page.text,
        ].take(2),
        ['not a', 'not b'],
      );
      expect(NoteCompression.isPlainNote(Uint8List.fromList(merged)), isTrue);
    });

    test('importing gives plain notes', () async {
      final plain = _note('merhaba');
      final compressed = NoteCompression.encode(plain);
      final picked = Directory('${folders.root.path}/picked')..createSync();
      final sbn2 = File('${picked.path}/a.sbn2')..writeAsBytesSync(compressed);
      final archive = Archive()
        ..addFile(ArchiveFile('main.sbn2', compressed.length, compressed))
        ..addFile(ArchiveFile('main.sbn2.0', 3, [1, 2, 3]));
      final sba = File('${picked.path}/b.sba')
        ..writeAsBytesSync(ZipEncoder().encode(archive));

      expect(await FileManager.importFile(sbn2.path, null), '/a');
      // importFile doesn't close it, so Windows can't delete it
      final opened = sba.copySync(
        '${Directory.systemTemp.createTempSync('note_compression').path}/b.sba',
      );
      expect(await FileManager.importFile(opened.path, null), '/b');
      expect(folders.readNote('a.sbn2'), plain);
      expect(folders.readNote('b.sbn2'), plain);
      expect(folders.readNote('b.sbn2.0'), [1, 2, 3]);

      ImportJob job(File file, [Map<String, ImportFile> assets = const {}]) =>
          ImportJob(
            name: file.uri.pathSegments.last.split('.').first,
            folder: const ['Toplu'],
            files: [
              ImportFile(
                name: file.uri.pathSegments.last,
                location: file.path,
                assets: assets,
              ),
            ],
          );
      final asset = File('${picked.path}/a.sbn2.0')..writeAsBytesSync([4]);
      final broken = File('${picked.path}/broken.sbn2')
        ..writeAsBytesSync(_damaged(plain)['half']!);
      final summary = await BulkImporter(
        jobs: [
          job(sbn2, {'0': ImportFile(name: 'a.sbn2.0', location: asset.path)}),
          job(sba),
          job(broken),
        ],
        targetFolder: null,
      ).run();
      expect(summary.added, ['/Toplu/a', '/Toplu/b']);
      expect(summary.failed.single.reason.error, ImportError.corrupt);
      expect(folders.readNote('Toplu/a.sbn2'), plain);
      expect(folders.readNote('Toplu/b.sbn2'), plain);
    });

    test('the server gets the plain form', () async {
      stows.username.value = 'test';
      stows.ncPassword.value = 'test';
      stows.encPassword.value = 'test';
      final iv = IV.fromLength(16);
      stows.key.value = Key.fromLength(32).base64;
      stows.iv.value = iv.base64;
      addTearDown(() {
        stows.username.value = '';
        stows.ncPassword.value = '';
        stows.encPassword.value = '';
      });

      final plain = _note('merhaba');
      SaberSyncFile syncFile(File file) => SaberSyncFile(
        remoteFile: null,
        remotePath: 'Saber/test.sbe',
        localFile: file,
      );
      Future<List<int>> upload(File file) async {
        final bytes = await const SaberSyncInterface().readLocalFile(
          syncFile(file),
        );
        return SaberSyncInterface.client!.encrypter.decryptBytes(
          Encrypted(bytes),
          iv: iv,
        );
      }

      final note = folders.writeNote('a.sbn2', plain);
      expect(await upload(note), plain);
      compress('a.sbn2');
      expect(await upload(note), plain);

      // An image that happens to be gzip isn't changed
      final gzipped = NoteCompression.encode(plain);
      expect(await upload(folders.writeNote('a.sbn2.0', gzipped)), gzipped);

      folders.writeNote('a.sbn2', _damaged(plain)['half']!);
      await expectLater(upload(note), throwsA(anything));
    });
  });

  group('Backups:', () {
    test('compressing a note does not cause a new backup', () async {
      final modified = DateTime(2026, 1, 2, 3, 4, 5);
      folders.writeNote('a.sbn2', _note('merhaba'), modified: modified);
      final manager = BackupManager(
        folder: folders.backups,
        remote: FakeRemoteStore(),
        quietPeriod: const Duration(milliseconds: 50),
      );
      final settings = folders.settings(keep: 5);
      expect(await manager.backUp(settings), BackupRunResult.created);
      compress('a.sbn2');
      expect(await manager.backUp(settings), BackupRunResult.unchanged);
      folders.writeNote('a.sbn2', _note('merhabalar'), modified: modified);
      expect(await manager.backUp(settings), BackupRunResult.created);
      compress('a.sbn2');
      expect(await manager.backUp(settings), BackupRunResult.unchanged);
    });

    test(
      'either form can be restored, and is recognised as the same',
      () async {
        final restorer = BackupRestorer(
          BackupManager(folder: folders.backups, remote: FakeRemoteStore()),
        );
        Future<RestoreReport> restore() async => (await restorer.restore(
          File(folders.zipPath),
          readBackup(folders.zipPath).notes,
        ))!;

        final plain = _note('merhaba');
        final compressed = NoteCompression.encode(plain);
        for (final (inBackup, onDisk) in [
          (plain, compressed),
          (compressed, plain),
        ]) {
          folders
            ..writeNote('a.sbn2', inBackup)
            ..writeNote('a.sbn2.0', [1]);
          await folders.createZip();
          folders.writeNote('a.sbn2', onDisk);
          expect((await restore()).identical, ['a']);

          folders.notes
            ..deleteSync(recursive: true)
            ..createSync();
          expect((await restore()).restored, ['a']);
          expect(folders.readNote('a.sbn2'), inBackup);

          folders.writeNote('a.sbn2', NoteCompression.encode(_note('başka')));
          expect((await restore()).renamed, {'a': 'a (2)'});
          folders.notes
            ..deleteSync(recursive: true)
            ..createSync();
        }
      },
    );
  });
}
