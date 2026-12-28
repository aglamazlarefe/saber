import 'dart:io';
import 'dart:typed_data';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/text_box.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/note_merger.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:sbn/has_size.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late Directory docs;

  setUp(() async {
    EditorState.forgetFinalSavesForTest();
    docs = await Directory.systemTemp.createTemp('saber_note_merger');
    await FileManager.init(
      documentsDirectory: docs.path,
      shouldWatchRootDirectory: false,
    );
  });
  tearDown(() => docs.delete(recursive: true));

  Uint8List read(String path) => FileManager.getFile(path).readAsBytesSync();

  Map<String, Uint8List> snapshot() => {
    for (final file in docs.listSync(recursive: true).whereType<File>())
      p.basename(file.path): file.readAsBytesSync(),
  };

  /// Writes a note with two pages, each with one stroke of [numPoints] points,
  /// an image and a PDF background, and an empty last page.
  Future<void> createNote(String path, int numPoints) async {
    final info = await EditorCoreInfo.loadFromFilePath(path);
    final pdf = File(p.join(docs.path, 'source.pdf'));
    await pdf.writeAsBytes([numPoints, 0]);

    for (var i = 0; i < 2; i++) {
      final stroke = Stroke(
        color: Stroke.defaultColor,
        pressureEnabled: false,
        options: StrokeOptions(isComplete: true),
        pageIndex: i,
        page: const HasSize(EditorPage.defaultSize),
        toolId: .fountainPen,
      );
      for (var n = 0; n < numPoints; n++) {
        stroke.addPoint(Offset(100.0 * n, 100));
      }
      info.pages.add(
        EditorPage(
          strokes: [stroke],
          textBoxes: [
            TextBox(
              id: 0,
              position: .zero,
              width: 200,
              fontSize: 20,
              text: '$path page $i',
            ),
          ],
          images: [
            PngEditorImage(
              id: info.nextImageId++,
              assetCache: info.assetCache,
              extension: '.png',
              imageProvider: MemoryImage(.fromList([numPoints, 1, i])),
              pageIndex: i,
              pageSize: null,
              dstRect: const .fromLTWH(10, 10, 50, 50),
              srcRect: const .fromLTWH(0, 0, 50, 50),
              onMoveImage: null,
              onDeleteImage: null,
              onMiscChange: null,
            ),
          ],
          backgroundImage: PdfEditorImage(
            id: info.nextImageId++,
            assetCache: info.assetCache,
            pdfBytes: null,
            pdfFile: pdf,
            pdfPage: i,
            pageIndex: i,
            pageSize: null,
            naturalSize: const Size(400, 600),
            onMoveImage: null,
            onDeleteImage: null,
            onMiscChange: null,
          ),
        ),
      );
    }
    info.pages.add(EditorPage());

    final (bson, assets) = info.saveToBinary(currentPageIndex: 1);
    await FileManager.getFile('$path.sbn2').writeAsBytes(bson);
    for (var i = 0; i < assets.length; i++) {
      await FileManager.getFile('$path.sbn2.$i')
          .writeAsBytes(await assets.getBytes(i));
    }
    await FileManager.getFile('$path.sbn2.p').writeAsBytes([numPoints, 9]);
    await pdf.delete();
    info.dispose();
  }

  test('merges pages with strokes, text, images and PDFs', () async {
    await createNote('/a', 3);
    await createNote('/b', 5);
    final before = snapshot();

    final path = await mergeNotes(['/b', '/a'], '/a');
    expect(path, '/a (2)');

    // The originals are byte for byte the same
    final after = snapshot();
    for (final MapEntry(:key, :value) in before.entries)
      expect(after[key], value, reason: key);

    final json = BsonCodec.deserialize(BsonBinary.from(read('$path.sbn2')));
    expect(json['v'], 19);
    final pages = (json['z'] as List).cast<Map>();
    expect(pages, hasLength(5));
    expect(pages.last.keys, unorderedEquals(['w', 'h']));

    final ids = <int>{};
    for (final (i, page) in pages.take(4).indexed) {
      final (name, numPoints) = i < 2 ? ('/b', 5) : ('/a', 3);
      final stroke = (page['s'] as List).single as Map;
      expect(stroke['i'], i);
      expect((page['tb'] as List).single['t'], '$name page ${i % 2}');

      final background = page['b'] as Map;
      expect(background['i'], i);
      expect(background['pdfi'], i % 2);
      expect(read('$path.sbn2.${background['a']}'), [numPoints, 0]);

      final image = (page['i'] as List).single as Map;
      expect(image['i'], i);
      expect(read('$path.sbn2.${image['a']}'), [numPoints, 1, i % 2]);
      ids.addAll([background['id'] as int, image['id'] as int]);
    }
    expect(ids, hasLength(8));
    expect(json['ni'], 8);

    // each PDF once, and four images
    expect(FileManager.doesFileExist('$path.sbn2.5'), isTrue);
    expect(FileManager.doesFileExist('$path.sbn2.6'), isFalse);
    // the preview of the note with the first page
    expect(read('$path.sbn2.p'), [5, 9]);

    final merged = await EditorCoreInfo.loadFromFilePath(path);
    addTearDown(merged.dispose);
    expect(merged.readOnly, isFalse);
    expect(
      [for (final page in merged.pages) page.strokes.length],
      [1, 1, 1, 1, 0],
    );
  });

  test('merges notes in old formats', () async {
    for (final (from, to) in [
      ('v11_image_svg.sbn', '/old.sbn'),
      ('v18_pencil.sbn2', '/pencil.sbn2'),
      ('v19_separate_assets.sbn2', '/new.sbn2'),
      ('v19_separate_assets.sbn2.0', '/new.sbn2.0'),
    ]) {
      await File('test/sbn_examples/$from').copy(FileManager.getFile(to).path);
    }
    final before = snapshot();
    const paths = ['/old', '/pencil', '/new'];
    final notes = [
      for (final path in paths) await EditorCoreInfo.loadFromFilePath(path),
    ];
    addTearDown(() {
      for (final note in notes) note.dispose();
    });

    final path = await mergeNotes(paths, '/merged');
    final merged = await EditorCoreInfo.loadFromFilePath(path);
    addTearDown(merged.dispose);

    List<int> strokesOf(Iterable<EditorPage> pages) => [
      for (final page in pages)
        if (page.isNotEmpty) page.strokes.length,
    ];
    expect(
      strokesOf(merged.pages),
      strokesOf(notes.expand((note) => note.pages)),
    );
    final after = snapshot();
    for (final MapEntry(:key, :value) in before.entries)
      expect(after[key], value, reason: key);
  });

  test('refuses notes that are not safe to merge', () async {
    await createNote('/a', 3);
    await FileManager.getFile(
      '/new.sbn2',
    ).writeAsBytes(BsonCodec.serialize({'v': 1000, 'z': <Object>[]}).byteList);
    await FileManager.getFile('/broken.sbn2').writeAsBytes([1, 2, 3]);
    final before = snapshot();

    await expectLater(
      mergeNotes(['/a', '/new', '/broken', '/gone'], '/merged'),
      throwsA(
        isA<MergeException>().having((e) => e.reasons, 'reasons', {
          '/new': ImportError.tooNew,
          '/broken': ImportError.corrupt,
          '/gone': ImportError.unreadable,
        }),
      ),
    );
    expect(snapshot().keys, before.keys);
  });

  test('a missing image leaves no new note behind', () async {
    await createNote('/a', 3);
    await createNote('/b', 5);
    await FileManager.getFile('/b.sbn2.1').delete();
    final before = snapshot();

    await expectLater(
      mergeNotes(['/a', '/b'], '/merged'),
      throwsA(
        isA<MergeException>().having((e) => e.reasons, 'reasons', {
          '/b': ImportError.missingAssets,
        }),
      ),
    );
    expect(snapshot().keys, unorderedEquals(before.keys));
  });
}
