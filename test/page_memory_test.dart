import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_asset_cache.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/canvas_gesture_detector.dart';
import 'package:saber/components/canvas/interactive_canvas.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_memory.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

int cachedOn(EditorPage page) =>
    page.strokes.fold(0, (sum, stroke) => sum + stroke.cachedOutlineLength);

int cachedOnAll(List<EditorPage> pages) =>
    pages.fold(0, (sum, page) => sum + cachedOn(page));

/// Does what painting the page at 100% zoom does.
void drawPage(EditorPage page) {
  for (final stroke in page.strokes) stroke.highQualityPath;
}

void main() {
  late EditorPage handwriting;

  /// Pages with the same real handwriting, but without anything cached.
  List<EditorPage> makePages(int count) => [
    for (var i = 0; i < count; i++)
      EditorPage(
        size: handwriting.size,
        strokes: [
          for (final stroke in handwriting.strokes)
            stroke.copy()..pageIndex = i,
        ],
      ),
  ];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupMockPathProvider();
    setupMockWindowManager();
    FlavorConfig.setup();
    await FileManager.init();

    final note = await EditorCoreInfo.loadFromFileContents(
      bsonBytes: File('test/demo_notes/Topology week 1.sbn2').readAsBytesSync(),
      path: '/page-memory',
      onlyFirstPage: false,
    );
    handwriting = note.pages.first;
    expect(handwriting.strokes.length, greaterThan(300));
  });

  group('outlines', () {
    for (final limited in [true, false]) {
      test('scrolling through 200 pages, limited: $limited', () {
        final pages = makePages(200);
        final rssBefore = ProcessInfo.currentRss;
        final trimming = Stopwatch();
        var highest = 0;
        for (var i = 0; i < pages.length; i++) {
          drawPage(pages[i]);
          if (!limited) continue;
          trimming.start();
          PageMemory.trim(pages, first: i, last: i);
          trimming.stop();
          highest = highest < cachedOnAll(pages) ? cachedOnAll(pages) : highest;
        }
        debugPrint(
          'limited: $limited, '
          'outline points: ${cachedOnAll(pages)}, '
          'RSS: +${(ProcessInfo.currentRss - rssBefore) >> 20} MB, '
          'trim: ${trimming.elapsedMicroseconds ~/ pages.length} us per page',
        );
        if (limited) {
          final perPage = cachedOn(pages.last);
          // the page that crosses the limit is kept
          expect(highest, lessThan(PageMemory.maxOutlineLength + perPage));
          expect(cachedOn(pages.first), 0);
          expect(cachedOn(pages[190]), perPage, reason: 'nearby page');
        } else {
          expect(
            cachedOnAll(pages),
            greaterThan(5 * PageMemory.maxOutlineLength),
          );
        }
      });
    }

    test('come back the same, and the strokes are unchanged', () {
      final page = makePages(1).single;
      drawPage(page);
      for (final stroke in page.strokes) stroke.lowQualityPath;
      final outlines = [
        for (final stroke in page.strokes)
          (
            List.of(stroke.lowQualityPolygon),
            List.of(stroke.highQualityPolygon),
            stroke.toSvgPath(),
          ),
      ];
      final json = jsonEncode(
        page.toJson(OrderedAssetCache()),
        toEncodable: (value) => value.toString(),
      );

      PageMemory.trim(
        [EditorPage(), page],
        first: 0,
        last: 0,
        margin: 0,
        limit: 0,
      );
      expect(cachedOn(page), 0);
      expect(
        jsonEncode(
          page.toJson(OrderedAssetCache()),
          toEncodable: (value) => value.toString(),
        ),
        json,
      );
      for (final (i, stroke) in page.strokes.indexed) {
        expect(stroke.lowQualityPolygon, outlines[i].$1);
        expect(stroke.highQualityPolygon, outlines[i].$2);
        expect(stroke.toSvgPath(), outlines[i].$3);
      }
    });

    test('that cannot be made again are kept', () {
      final page = EditorPage();
      final stroke = Stroke(
        color: Stroke.defaultColor,
        pressureEnabled: true,
        options: StrokeOptions(size: 5, isComplete: false),
        pageIndex: 0,
        page: page,
        toolId: ToolId.fountainPen,
      );
      for (var i = 0; i < 40; i++) {
        stroke.addPoint(Offset(100 + i * i / 4, 100 + i * 3));
      }
      stroke
        ..options.isComplete = true
        ..markPolygonNeedsUpdating();
      page.strokes.add(stroke);

      final outline = stroke.highQualityPolygon;
      stroke.dropCachedOutlines();
      expect(stroke.highQualityPolygon, same(outline));

      stroke.addPoint(const Offset(600, 300));
      expect(stroke.highQualityPolygon, isNot(same(outline)));
    });
  });

  testWidgets('the editor drops the outlines of far pages', (tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(home: Editor(path: '/page-memory-editor')),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    final editor = tester.state<EditorState>(find.byType(Editor));
    addTearDown(editor.cancelAutosaveAndMarkSaved);
    final pages = editor.coreInfo.pages
      ..clear()
      ..addAll(makePages(30));
    final controller = tester
        .widget<InteractiveCanvasViewer>(find.byType(InteractiveCanvasViewer))
        .transformationController!;

    Future<void> showPage(int index) async {
      CanvasGestureDetector.scrollToPage(
        pageIndex: index,
        pages: pages,
        screenWidth: 800,
        transformationController: controller,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
    }

    for (var i = 0; i < pages.length; i++) await showPage(i);
    expect(cachedOn(pages.first), 0);
    expect(cachedOn(pages[28]), greaterThan(0));
    expect(cachedOn(pages.last), greaterThan(0));

    await showPage(0);
    expect(cachedOn(pages.first), greaterThan(0));

    tester.binding.handleMemoryPressure();
    expect(cachedOn(pages.first), greaterThan(0), reason: 'still visible');
    expect(cachedOnAll(pages.sublist(3)), 0);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(seconds: 10));
  });

  group('writeAssets', () {
    final photo = Uint8List.fromList(List.generate(1000, (i) => i % 256));
    final longAgo = DateTime(2020);
    late AssetCache cache;
    late String note;
    var run = 0;

    setUp(() {
      cache = AssetCache();
      note = '/page-memory-assets-${run++}.sbn2';
    });
    tearDown(() => cache.dispose());

    File fileAt(int index) => FileManager.getFile('$note.$index');

    /// Puts files on disk like those of a note that was saved earlier.
    /// The file at index `i` contains `[i]`.
    List<File> createFiles(int count) => [
      for (var i = 0; i < count; i++)
        fileAt(i)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync([i])
          ..setLastModifiedSync(longAgo),
    ];

    /// Opens the note, which uses the asset files in [used].
    void openNote(List<File> used) {
      cache.dispose();
      cache = AssetCache();
      final assets = OrderedAssetCache();
      used.forEach(assets.addFile);
      cache.findAssetFiles(note, assets);
    }

    /// Saves a note that uses [items], and returns their indices.
    Future<List<int>> save(List<Object> items) async {
      late final List<int> indices;
      final (_, assets) = cache.assignIndices(note, (assets) {
        indices = [
          for (final item in items)
            if (item is File)
              assets.addFile(item)
            else
              assets.addBytes(item as List<int>),
        ];
        return (const {}, assets);
      });
      await cache.writeAssets(assets, note);
      await FileManager.removeUnusedAssets(note, numAssets: assets.length);
      return indices;
    }

    List<List<int>> onDisk() => [
      for (var i = 0; fileAt(i).existsSync(); i++) fileAt(i).readAsBytesSync(),
    ];

    test("leaves the note's own files alone", () async {
      final files = createFiles(2);
      openNote(files);
      expect(await save(files), [0, 1]);
      expect(fileAt(0).lastModifiedSync(), longAgo);
      expect(fileAt(1).lastModifiedSync(), longAgo);
      expect(onDisk(), [
        [0],
        [1],
      ]);
    });

    test('writes assets that are only in memory, once', () async {
      expect(await save([photo]), [0]);
      expect(onDisk(), [photo]);

      final written = fileAt(0).lastModifiedSync();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await save([photo]);
      expect(fileAt(0).lastModifiedSync(), written);
    });

    test('writes again if the file changed', () async {
      await save([photo]);
      fileAt(0)
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(longAgo);
      await save([photo]);
      expect(onDisk(), [photo]);

      fileAt(0).deleteSync();
      await save([photo]);
      expect(onDisk(), [photo]);
    });

    test('an imported file is copied once, then may disappear', () async {
      final picked = File('${Directory.systemTemp.path}/page-memory-picked.pdf')
        ..writeAsBytesSync(photo);
      await save([picked]);
      picked.deleteSync();
      await save([picked]);
      expect(onDisk(), [photo]);
    });

    test('a photo before a PDF never replaces the PDF', () async {
      final [pdf, image] = createFiles(2);
      openNote([pdf, image]);
      for (var i = 0; i < 3; i++) {
        expect(await save([photo, pdf, image]), [2, 0, 1]);
        expect(onDisk(), [
          [0],
          [1],
          photo,
        ]);
      }
    });

    test('a deleted asset is still there for undo', () async {
      final files = createFiles(3);
      openNote(files);
      for (var i = 0; i < 3; i++) {
        expect(await save(files.sublist(1)), [1, 2]);
      }
      expect(await save(files), [0, 1, 2]);
      expect(onDisk(), [
        [0],
        [1],
        [2],
      ]);
    });

    test('files of deleted assets are used again after reopening', () async {
      final files = createFiles(4);
      openNote([files[1]]);
      expect(await save([files[1]]), [1]);
      expect(onDisk(), [
        [0],
        [1],
      ], reason: 'only files at the end can be removed');
      expect(await save([photo, files[1]]), [0, 1]);
      expect(onDisk(), [
        photo,
        [1],
      ]);
    });

    test('a missing file does not keep the rest from being saved', () async {
      final files = createFiles(2);
      openNote(files);
      files[1].deleteSync();
      expect(await save([...files, photo]), [0, 1, 2]);
      expect(fileAt(2).readAsBytesSync(), photo);
    });

    test('keeps the assets after the note was renamed', () async {
      final files = createFiles(2);
      openNote(files);
      await save([photo, ...files]);
      final oldNote = note;
      note = '/page-memory-renamed-$run.sbn2';
      for (var i = 0; i < 3; i++) {
        FileManager.getFile('$oldNote.$i').renameSync(fileAt(i).path);
      }
      cache.onNoteMoved(oldNote, note);

      for (final items in [
        [photo, ...files],
        files,
      ]) {
        await save(items);
        expect(onDisk(), [
          [0],
          [1],
          photo,
        ]);
      }
    });
  });
}
