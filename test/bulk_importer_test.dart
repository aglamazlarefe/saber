import 'dart:io';

import 'package:archive/archive.dart';
import 'package:bson/bson.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/import/bulk_importer.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/import/import_plan.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

const _portrait = PdfPageFormat(400, 600);
const _landscape = PdfPageFormat(600, 400);

/// "Converts" Word files, which are PDFs in these tests.
class const _FakeWordConverter({final WordConversionError? error})
    implements WordConverter {
  @override
  bool get isSupported => true;

  @override
  Future<void> convertToPdf(String input, String output) async {
    if (error != null) throw WordConversionException(error!);
    await File(input).copy(output);
  }

  @override
  Future<void> cancel() async {}
}

/// Other tests running at the same time shouldn't share the temporary folder.
void _setTempFolder(String path) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => path,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockPrinting();
  setupMockWindowManager();
  FlavorConfig.setup();

  late Directory docs;
  late Directory picked;

  setUpAll(pdfrxFlutterInitialize);

  setUp(() async {
    EditorState.forgetFinalSavesForTest();
    docs = await Directory.systemTemp.createTemp('saber_bulk_docs');
    picked = await Directory.systemTemp.createTemp('saber_bulk_picked');
    _setTempFolder(p.join(picked.path, 'temp'));
    await FileManager.init(
      documentsDirectory: docs.path,
      shouldWatchRootDirectory: false,
    );
  });

  tearDown(() async {
    WordConverter.instance = const WordConverter();
    await picked.delete(recursive: true);
    await docs.delete(recursive: true);
  });

  Future<ImportFile> writeFile(String name, List<int> bytes) async {
    final file = File(p.join(picked.path, name));
    await file.writeAsBytes(bytes);
    return ImportFile(name: name, location: file.path);
  }

  Future<ImportFile> writePdf(String name, List<PdfPageFormat> pages) async {
    final pdf = pw.Document();
    for (final format in pages) {
      pdf.addPage(
        pw.Page(
          pageFormat: format,
          build: (_) => pw.Container(width: 50, height: 50),
        ),
      );
    }
    return writeFile(name, await pdf.save());
  }

  Future<ImportFile> writeBrokenPdf(String name) =>
      writeFile(name, '%PDF-1.7 broken'.codeUnits);

  ImportJob job(String name, List<ImportFile> files) =>
      ImportJob(name: name, folder: const [], files: files);

  Future<ImportSummary> run(List<ImportJob> jobs, {String? folder}) =>
      BulkImporter(jobs: jobs, targetFolder: folder).run();

  Uint8List read(String path) => FileManager.getFile(path).readAsBytesSync();

  Map<String, dynamic> readNote(String path) =>
      BsonCodec.deserialize(BsonBinary.from(read('$path.sbn2')));

  /// All files in the documents directory, without previews.
  Set<String> filesInDocs() => {
    for (final file in docs.listSync(recursive: true).whereType<File>())
      if (!file.path.endsWith('.p'))
        p.relative(file.path, from: docs.path).replaceAll(r'\', '/'),
  };

  testWidgets('a PDF gives the same note as in the editor', (tester) async {
    final file = (await tester.runAsync(
      () => writePdf('a.pdf', [_portrait, _portrait]),
    ))!;
    final summary = (await tester.runAsync(
      () => run([
        job('a', [file]),
      ], folder: '/English'),
    ))!;
    expect(summary.failed, isEmpty);
    expect(summary.added, ['/English/a']);
    expect(read('/English/a.sbn2.0'), File(file.location).readAsBytesSync());

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(home: Editor(path: '/b', isNew: true)),
      ),
    );
    final editor = tester.state<EditorState>(find.byType(Editor));
    for (var i = 0; i < 20 && editor.coreInfo.readOnly; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.runAsync(() => editor.importPdfFromFilePath(file.location));
    final (expected, _) = editor.coreInfo.toJson();

    final note = readNote('/English/a');
    expect(note['z'], expected['z']);
    for (final key in ['v', 'ni', 'b', 'p', 'l', 'lt', 'col'])
      expect(note[key], expected[key], reason: key);
    expect(note['v'], 19);

    // The PDF pages were never built, so nothing is left to load
    editor.cancelAutosaveAndMarkSaved();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(seconds: 10));
  });

  test('two PDFs in one note keep their own pages and asset', () async {
    final a = await writePdf('a.pdf', [_portrait, _portrait]);
    final b = await writePdf('b.pdf', [_portrait, _landscape, _portrait]);
    final summary = await run([
      job('ab', [a, b]),
    ]);

    expect(summary.failed, isEmpty);
    expect(filesInDocs(), {'ab.sbn2', 'ab.sbn2.0', 'ab.sbn2.1'});
    expect(read('/ab.sbn2.0'), File(a.location).readAsBytesSync());
    expect(read('/ab.sbn2.1'), File(b.location).readAsBytesSync());

    final note = await EditorCoreInfo.loadFromFilePath('/ab');
    addTearDown(note.dispose);
    expect(note.pages, hasLength(6));
    expect(note.pages.last.isEmpty, isTrue);
    expect(
      [for (final page in note.pages) page.size.aspectRatio > 1],
      [false, false, false, true, false, false],
    );

    final images = [
      for (final page in readNote('/ab')['z'] as List) (page as Map)['b'],
    ];
    expect(images.last, isNull);
    images.removeLast();
    expect([for (final image in images) image['a']], [0, 0, 1, 1, 1]);
    expect([for (final image in images) image['pdfi']], [0, 1, 0, 1, 2]);
    expect([for (final image in images) image['i']], [0, 1, 2, 3, 4]);
    expect({for (final image in images) image['id']}, hasLength(5));
  });

  test('a note with the same name is never overwritten', () async {
    await FileManager.getFile('/a.sbn2').writeAsBytes([1]);
    await FileManager.getFile('/A 2.sbn').writeAsBytes([2]);
    final a = await writePdf('a.pdf', [_portrait]);

    final summary = await run([
      job('a', [a]),
      job('a', [a]),
      job('A 2', [a]),
    ]);

    expect(summary.added, ['/a (2)', '/a (3)', '/A 2 (2)']);
    expect(read('/a.sbn2'), [1]);
    expect(read('/A 2.sbn'), [2]);
  });

  test('a broken PDF is reported, and the rest continues', () async {
    final a = await writePdf('a.pdf', [_portrait]);
    final broken = await writeBrokenPdf('broken.pdf');
    final b = await writePdf('b.pdf', [_portrait]);
    final missing = ImportFile(
      name: 'missing.pdf',
      location: p.join(picked.path, 'missing.pdf'),
    );

    final summary = await run([
      job('merged', [a, broken, b]),
      job('broken', [broken]),
      job('missing', [missing]),
      job('b', [b]),
    ]);

    expect(summary.added, ['/merged', '/b']);
    expect(summary.wasCancelled, isFalse);
    expect(
      [for (final failure in summary.failed) failure.file],
      [broken, broken, missing],
    );
    expect(
      [for (final failure in summary.failed) failure.reason.error],
      <ImportError>[.corrupt, .corrupt, .unreadable],
    );
    expect(filesInDocs(), {
      'merged.sbn2',
      'merged.sbn2.0',
      'merged.sbn2.1',
      'b.sbn2',
      'b.sbn2.0',
    });
    expect(readNote('/merged')['z'], hasLength(3));
  });

  test('cancelling keeps finished notes and leaves nothing else', () async {
    final a = await writePdf('a.pdf', [_portrait]);
    final b = await writePdf('b.pdf', [_portrait]);
    final c = await writePdf('c.pdf', [_portrait]);

    final importer = BulkImporter(
      jobs: [
        job('a', [a]),
        job('bc', [b, c]),
        job('c', [c]),
      ],
      targetFolder: null,
    );
    importer.progress.addListener(() {
      if (importer.progress.value.fileName == 'c.pdf') importer.cancel();
    });
    final summary = await importer.run();

    expect(summary.wasCancelled, isTrue);
    expect(summary.added, ['/a']);
    expect(summary.failed, isEmpty);
    expect(filesInDocs(), {'a.sbn2', 'a.sbn2.0'});
  });

  test('Word files are converted, and temporary files deleted', () async {
    WordConverter.instance = const _FakeWordConverter();
    final pdf = await writePdf('a.pdf', [_portrait]);
    final word = await writeFile(
      'a.docx',
      await File(pdf.location).readAsBytes(),
    );
    final summary = await run([
      job('a', [word]),
    ]);

    expect(summary.added, ['/a']);
    expect(read('/a.sbn2.0'), File(pdf.location).readAsBytesSync());
    expect(File(word.location).existsSync(), isTrue);
    final temp = Directory(p.join(picked.path, 'temp', 'bulk_import'));
    expect(temp.listSync(), isEmpty);
  });

  test('a Word file that fails keeps its reason', () async {
    WordConverter.instance = const _FakeWordConverter(error: .encrypted);
    final word = await writeFile('a.docx', [1]);
    final summary = await run([
      job('a', [word]),
    ]);

    expect(summary.added, isEmpty);
    expect(
      summary.failed.single.reason.wordError,
      WordConversionError.encrypted,
    );
    expect(filesInDocs(), isEmpty);
  });

  group('Saber notes', () {
    late Uint8List bson;
    setUp(() {
      bson = BsonCodec.serialize({
        'v': 19,
        'z': [
          {
            'b': {'e': '.pdf', 'a': 1, 'nw': 1.0, 'nh': 1.0},
            'i': [
              {'e': '.png', 'a': 0},
            ],
          },
        ],
      }).byteList;
    });

    test('are added with their assets', () async {
      final note = await writeFile('n.sbn2', bson);
      final summary = await run([
        job('n', [
          ImportFile(
            name: note.name,
            location: note.location,
            assets: {
              '0': await writeFile('n.sbn2.0', [1]),
              '1': await writeFile('n.sbn2.1', [2]),
            },
          ),
        ]),
      ]);

      expect(summary.added, ['/n']);
      expect(read('/n.sbn2'), bson);
      expect(read('/n.sbn2.0'), [1]);
      expect(read('/n.sbn2.1'), [2]);
    });

    test('are added from archives', () async {
      final archive = Archive()
        ..addFile(ArchiveFile('main.sbn2', bson.length, bson))
        ..addFile(ArchiveFile('main.sbn2.1', 1, [2]))
        ..addFile(ArchiveFile('main.sbn2.0', 1, [1]));
      final note = await writeFile('n.sba', ZipEncoder().encode(archive));
      final summary = await run([
        job('n', [note]),
      ]);

      expect(summary.added, ['/n']);
      expect(read('/n.sbn2'), bson);
      expect(read('/n.sbn2.0'), [1]);
      expect(read('/n.sbn2.1'), [2]);
    });

    test('that are broken or incomplete are refused', () async {
      final summary = await run([
        job('a', [await writeFile('a.sbn2', bson)]),
        job('b', [
          await writeFile('b.sbn2', [1, 2, 3]),
        ]),
        job('c', [
          await writeFile('c.sba', [1, 2, 3]),
        ]),
        job('d', [await writeFile('d.sbn', 'nonsense'.codeUnits)]),
      ]);

      expect(summary.added, isEmpty);
      expect(
        [for (final failure in summary.failed) failure.reason.error],
        <ImportError>[.missingAssets, .corrupt, .corrupt, .corrupt],
      );
      expect(filesInDocs(), isEmpty);
    });
  });
}
