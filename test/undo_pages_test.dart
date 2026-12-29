import 'dart:io';
import 'dart:math';

import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/components/toolbar/editor_page_manager.dart';
import 'package:saber/components/toolbar/toolbar.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_bookmark.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Undo and redo must act on the right page, also after pages were
/// inserted, duplicated, deleted or reordered.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    setupMockPathProvider();
    setupMockPrinting();
    setupMockWindowManager();
    FlavorConfig.setup();
    await pdfrxFlutterInitialize();
    await FileManager.init(shouldWatchRootDirectory: false);
  });
  setUp(() {
    EditorState.forgetFinalSavesForTest();
    stows.autosaveDelay.value = -1;
    stows.eraserWholeStrokes.value = true;
    Select.currentSelect.unselect();
  });

  group('undo and redo after', () {
    testWidgets('inserting a page before a stroke', (tester) async {
      final note = await _Note.open(tester);
      note.draw(0);
      note.draw(1);
      note.state.insertPageAfter(0);
      note.erase(2);
      note.state.undo();
      expect(note.strokeCounts, [1, 0, 1, 0]);
      note.state.redo();
      expect(note.strokeCounts, [1, 0]);
      note.state.undo();
      await note.undoAndRedoAll();
    });

    testWidgets('moving a stroke, then inserting a page', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.draw(0));
      await note.step(() => note.draw(1));
      await note.step(() => note.moveStroke(1, -1));
      await note.step(() => note.state.insertPageAfter(-1));
      await note.step(() => note.moveStroke(1, 1));
      await note.step(() => note.erase(1));
      await note.undoAndRedoAll();
    });

    testWidgets('duplicating a page', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.draw(0));
      await note.step(() => note.addImage(0));
      await note.step(() => note.draw(1));
      await note.step(() => note.addImage(1));
      await note.step(() => note.manager.duplicatePage(0));
      // this can't be undone, but the copy must have it
      note.state.coreInfo.pages[2].backgroundImage = note.newImage(2);
      note.forget();
      await note.step(() => note.manager.duplicatePage(2));
      expect(note.state.coreInfo.pages[3].backgroundImage, isNotNull);
      note.expectRightPageIndices();
      await note.step(() => note.erase(3));
      await note.step(() => note.state.onDeleteImage(note.images(2).single));
      await note.undoAndRedoAll();
      await note.close();
    });

    testWidgets('deleting a page', (tester) async {
      final note = await _Note.open(tester);
      for (var i = 0; i < 3; i++) {
        await note.step(() => note.draw(i));
      }
      // this stroke is on no page while its page is deleted and restored
      await note.step(() => note.draw(1));
      await note.step(() => note.erase(1));
      await note.step(() => note.manager.deletePage(1));
      await note.step(() => note.manager.deletePage(0));
      await note.step(() => note.draw(0));
      await note.step(() => note.erase(0));
      await note.undoAndRedoAll();
    });

    testWidgets('erasing, then inserting', (tester) async {
      for (final whole in [true, false]) {
        stows.eraserWholeStrokes.value = whole;
        final note = await _Note.open(tester);
        await note.step(() => note.draw(1));
        await note.step(() => note.erase(1));
        await note.step(() => note.state.insertPageAfter(0));
        await note.step(() => note.draw(2));
        await note.step(() => note.state.insertPageAfter(0));
        await note.step(() => note.erase(3));
        await note.undoAndRedoAll();
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('reordering pages', (tester) async {
      final note = await _Note.open(tester);
      for (var i = 0; i < 3; i++) {
        await note.step(() => note.draw(i));
      }
      await note.reorder(0, 2);
      await note.step(() => note.draw(0));
      await note.reorder(3, 0);
      await note.step(() => note.erase(2));
      await note.undoAndRedoAll();
    });

    testWidgets('inserting a page before typed text', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.draw(1));
      await note.step(() => note.type(1, 'one '));
      await note.step(() => note.state.insertPageAfter(0));
      await note.step(() => note.type(2, 'two '));
      await note.step(() => note.manager.deletePage(0));
      await note.step(() => note.type(1, 'three '));
      await note.step(() => note.draw(0));
      await note.undoAndRedoAll();
    });

    testWidgets('changing colors on a page that moved', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.draw(1));
      await note.step(() => note.changeColor(1, Colors.red));
      await note.step(() => note.state.insertPageAfter(0));
      await note.step(() => note.changeColor(2, Colors.green));
      await note.undoAndRedoAll();
    });
  });

  testWidgets('a mixed sequence', (tester) async {
    final note = await _Note.open(tester);
    await note.step(() => note.draw(0));
    await note.step(() => note.draw(1));
    await note.step(() => note.addImage(1));
    await note.step(() => note.addTextBox(2, 'box'));
    await note.step(() => note.state.insertPageAfter(0));
    await note.step(() => note.type(1, 'text'));
    await note.step(() => note.moveStroke(2, 1));
    await note.step(() => note.manager.duplicatePage(3));
    await note.step(() => note.bookmark(4));
    await note.reorder(3, 1);
    await note.step(() => note.state.onDeleteImage(note.images(3).single));
    await note.step(() => note.manager.clearPage(4));
    await note.step(() => note.changeColor(1, Colors.blue));
    await note.step(() => note.manager.deletePage(0));
    await note.step(() => note.draw(4));
    await note.step(note.state.clearAllPages);
    await note.step(() => note.draw(2));
    await note.undoAndRedoAll();
    await note.undoAndRedoAll();
    await note.close();
  });

  testWidgets('blank last pages that were removed come back', (tester) async {
    final note = await _Note.open(tester);
    await note.step(() => note.draw(0));
    // inserted after the blank last page, which is only kept while needed
    await note.step(() => note.state.insertPageAfter(1));
    await note.step(() => note.type(2, 'text'));
    await note.step(() => note.bookmark(2));
    await note.step(() => note.bookmark(2));
    await note.step(() => note.draw(2));
    await note.step(() => note.moveStroke(2, -1));
    await note.step(() => note.moveStroke(1, -1));
    for (var i = 0; i < 3; i++) await note.undoAndRedoAll();
    await tester.pump();
  });

  testWidgets('a move and then pages that disappear', (tester) async {
    final note = await _Note.open(tester);
    await note.step(() => note.draw(0));
    await note.step(() => note.draw(2));
    await note.step(() => note.moveStroke(2, -1));
    await note.step(() => note.draw(1));
    await note.step(() => note.manager.clearPage(1));
    await note.undoAndRedoAll();
  });

  testWidgets('erasing the last stroke while still dragging', (tester) async {
    final note = await _Note.open(tester, size: const Size(400, 2200));
    note.draw(0);
    note.draw(2);
    await tester.pumpAndSettle();
    final box = note.state.coreInfo.pages[2].renderBox!;
    note.state.currentTool = Eraser();
    final path = [
      for (final x in [100.0, 150.0, 200.0, 300.0])
        box.localToGlobal(Offset(x, 105)),
    ];
    final gesture = await tester.startGesture(
      box.localToGlobal(const Offset(100, 60)),
    );
    for (final position in path) {
      await gesture.moveTo(position);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(note.strokeCounts, [1, 0]);
    note.state.undo();
    expect(note.strokeCounts, [1, 0, 1, 0]);
    note.expectRightPageIndices();
    await tester.pumpAndSettle();
  });

  testWidgets('a restored page can be drawn on', (tester) async {
    final note = await _Note.open(tester);
    note.draw(0);
    note.draw(1);
    await tester.pumpAndSettle();
    expect(note.state.coreInfo.pages.first.renderBox!.attached, isTrue);
    note.manager.deletePage(0);
    await tester.pumpAndSettle();
    note.state.undo();
    await tester.pumpAndSettle();
    await tester.timedDrag(
      find.byType(Editor),
      const Offset(50, 0),
      const Duration(milliseconds: 100),
    );
    await tester.pumpAndSettle();
    expect(note.strokeCounts.first, 2);
  });

  testWidgets('the selection stays on its page', (tester) async {
    final note = await _Note.open(tester);
    note.draw(1);
    note.select(1);
    final result = Select.currentSelect.selectResult;
    note.state.insertPageAfter(0);
    expect(result.pageIndex, 2);
    await note.reorder(2, 0);
    expect(result.pageIndex, 0);
    note.manager.deletePage(0);
    expect(Select.currentSelect.doneSelecting, isFalse);

    // undoing the move of a stroke isn't about another selection
    note.state.undo();
    note.draw(0);
    await note.step(() => note.moveStroke(0, 1));
    note.draw(3);
    note.state.undo();
    note.draw(0);
    note.state.undo();
    note.select(0);
    note.state.undo();
    expect(Select.currentSelect.doneSelecting, isFalse);
    note.expectRightPageIndices();
  });

  testWidgets('reordering is saved, and keeps the reader in place', (
    tester,
  ) async {
    final note = await _Note.open(tester);
    for (var i = 0; i < 4; i++) note.draw(i);
    final pages = note.state.coreInfo.pages;
    note.state.cancelAutosaveAndMarkSaved();
    final jump = note.state.jumpToPage(2);
    await tester.pump();
    await jump;
    final reading = pages[note.state.currentPageIndex];
    expect(reading, pages[2]);

    await note.reorder(0, 3);
    expect(note.state.history.isCurrentStateSaved, isFalse);
    expect(note.state.currentPageIndex, 1);
    expect(pages[1], reading);
    note.state.undo();
    expect(note.state.history.isCurrentStateSaved, isTrue);
    expect(pages[note.state.currentPageIndex], reading);
    note.state.redo();
    expect(pages[note.state.currentPageIndex], reading);

    note.state.coreInfo.readOnlyReason = .versionTooNew;
    await note.reorder(0, 1);
    expect(pages[1], reading);
    note.state.coreInfo.readOnlyReason = null;
  });

  testWidgets('importing a PDF before a page', (tester) async {
    final note = await _Note.open(tester);
    await note.step(() => note.draw(0));
    await note.reorder(1, 0);
    // the PDF goes before the last page, which isn't blank now
    final file = (await tester.runAsync(() async {
      final pdf = pw.Document()
        ..addPage(pw.Page(build: (_) => pw.SizedBox()))
        ..addPage(pw.Page(build: (_) => pw.SizedBox()));
      final folder = await Directory.systemTemp.createTemp('saber_undo_pdf');
      return File('${folder.path}/a.pdf').writeAsBytes(await pdf.save());
    }))!;
    await tester.runAsync(() => note.state.importPdfFromFilePath(file.path));
    await note.step(() {}); // only checks the numbers
    expect(note.strokeCounts, [0, 0, 0, 1]);
    note.forget();
    await note.step(() => note.erase(3));
    await note.undoAndRedoAll();

    note.state.undo(); // erase
    note.state.undo(); // import
    expect(note.strokeCounts, [0, 1, 0]);
    note.expectRightPageIndices();
    note.state.redo();
    expect(note.strokeCounts, [0, 0, 0, 1, 0]);
    note.expectRightPageIndices();
    await note.close();
  });

  testWidgets('a note that was saved with wrong indices', (tester) async {
    final page = EditorPage();
    final info = EditorCoreInfo(filePath: '/wrong-indices')
      ..pages = [
        EditorPage(),
        page
          ..strokes.add(
            Stroke(
                color: Colors.black,
                pressureEnabled: false,
                options: StrokeOptions(),
                pageIndex: 0,
                page: page,
                toolId: .fountainPen,
              )
              ..addPoint(const Offset(100, 100))
              ..addPoint(const Offset(200, 100))
              ..addPoint(const Offset(300, 100)),
          ),
        EditorPage(),
      ];
    final (bson, _) = info.saveToBinary(currentPageIndex: null);
    await tester.runAsync(
      () => FileManager.writeFile(
        '/wrong-indices${Editor.extension}',
        bson,
        awaitWrite: true,
      ),
    );
    final note = await _Note.open(tester, path: '/wrong-indices');
    expect(note.strokeCounts, [0, 1, 0]);
    note.expectRightPageIndices();
    await note.step(() => note.erase(1));
    await note.undoAndRedoAll();
  });

  for (var seed = 0; seed < 20; seed++) {
    testWidgets('random changes, seed $seed', (tester) async {
      stows.eraserWholeStrokes.value = seed.isEven;
      final random = Random(seed);
      final note = await _Note.open(tester);
      for (var i = 0; i < 250; i++) {
        await note.randomStep(random);
      }
      await note.undoAndRedoAll();
      await note.close();
    });
  }
}

/// An open note, with the expected content after each change.
class _Note {
  new _(this.tester, this.state) {
    _snapshots.add(snapshot());
  }

  static Future<_Note> open(
    WidgetTester tester, {
    Size size = const Size(1000, 800),
    String? path,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          localizationsDelegates: const [
            ...GlobalMaterialLocalizations.delegates,
            FlutterQuillLocalizations.delegate,
          ],
          home: Editor(path: path),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      if (path != null) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
    final state = tester.state<EditorState>(find.byType(Editor));
    expect(state.coreInfo.readOnly, isFalse);
    addTearDown(state.cancelAutosaveAndMarkSaved);
    return _Note._(tester, state);
  }

  /// Images are only unloaded a few seconds after they were shown.
  Future<void> close() async {
    await tester.pump();
    state.cancelAutosaveAndMarkSaved();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  final WidgetTester tester;
  final EditorState state;

  /// The content after each change that can be undone or redone.
  final _snapshots = <List<String>>[];
  var _current = 0;

  EditorPageManager get manager =>
      state.pageManager(state.context) as EditorPageManager;

  List<EditorImage> images(int page) => state.coreInfo.pages[page].images;

  List<int> get strokeCounts => [
    for (final page in state.coreInfo.pages) page.strokes.length,
  ];

  /// What is on each page, without the blank pages at the end.
  List<String> snapshot() {
    List<String> sorted(Iterable<String> items) => items.toList()..sort();
    final pages = [
      for (final page in state.coreInfo.pages)
        [
          sorted([
            for (final stroke in page.strokes)
              '${identityHashCode(stroke)} ${stroke.color} '
                  '${stroke.lowQualityPolygon.firstOrNull}',
          ]),
          sorted([
            for (final image in page.images)
              '${identityHashCode(image)} ${image.dstRect}',
          ]),
          if (page.backgroundImage case final image?) identityHashCode(image),
          sorted([for (final box in page.textBoxes) '${box.toJson()}']),
          page.quill.controller.document.toPlainText().trim(),
          page.bookmark?.toJson(),
        ].toString(),
    ];
    final blank = [[], [], [], '', null].toString();
    while (pages.isNotEmpty && pages.last == blank) pages.removeLast();
    return pages;
  }

  void expectRightPageIndices() {
    for (final (index, page) in state.coreInfo.pages.indexed) {
      for (final stroke in page.strokes) expect(stroke.pageIndex, index);
      for (final image in page.images) expect(image.pageIndex, index);
      if (page.backgroundImage case final image?) {
        expect(image.pageIndex, index);
      }
    }
  }

  /// Does one change, and remembers the content after it.
  Future<void> step(void Function() change) async {
    final before = state.history.lastChange;
    change();
    await tester.idle();
    expectRightPageIndices();
    if (identical(state.history.lastChange, before)) return;
    _snapshots.length = _current + 1;
    _snapshots.add(snapshot());
    _current++;
  }

  /// Makes what is there now the first state that [undoAndRedoAll] expects.
  void forget() {
    _snapshots
      ..clear()
      ..add(snapshot());
    _current = 0;
  }

  Future<void> _undo() async {
    state.undo();
    await tester.idle();
    _current--;
    expect(snapshot(), _snapshots[_current], reason: 'undo to $_current');
    expectRightPageIndices();
  }

  Future<void> _redo() async {
    state.redo();
    await tester.idle();
    _current++;
    expect(snapshot(), _snapshots[_current], reason: 'redo to $_current');
    expectRightPageIndices();
  }

  /// Undoes and redoes every change done with [step] (or else, every change).
  Future<void> undoAndRedoAll() async {
    if (_snapshots.length == 1) {
      final after = snapshot();
      var count = 0;
      while (state.history.canUndo) {
        state.undo();
        count++;
      }
      expect(snapshot(), isEmpty);
      for (; count > 0; count--) state.redo();
      expect(snapshot(), after);
      expectRightPageIndices();
      return;
    }
    while (_current > 0 && state.history.canUndo) await _undo();
    while (_current < _snapshots.length - 1) await _redo();
    expect(state.history.canRedo, isFalse);
  }

  void draw(int page) {
    state.createPage(page);
    final pen = Pen.currentPen;
    state.currentTool = pen;
    state.dragPageIndex = page;
    pen.onDragStart(
      const Offset(100, 100),
      state.coreInfo.pages[page],
      page,
      null,
    );
    pen.onDragUpdate(const Offset(200, 110), null);
    pen.onDragUpdate(const Offset(300, 100), null);
    state.onDrawEnd(ScaleEndDetails());
  }

  void erase(int page) {
    final eraser = Eraser(size: 10);
    state.currentTool = eraser;
    state.dragPageIndex = page;
    eraser.erase(
      const Offset(200, 50),
      const Offset(200, 150),
      state.coreInfo.pages[page].strokes,
    );
    state.onDrawEnd(ScaleEndDetails());
  }

  void select(int page) {
    final select = Select.currentSelect;
    state.currentTool = select;
    select.selectResult = SelectResult(
      pageIndex: page,
      strokes: [state.coreInfo.pages[page].strokes.last],
      images: [],
      path: Path(),
      pageIndexStart: page,
    );
    select.doneSelecting = true;
  }

  void moveStroke(int page, int pageOffset) {
    select(page);
    final select_ = Select.currentSelect;
    const offset = Offset(7, 5);
    for (final Stroke stroke in select_.selectResult.strokes) {
      stroke.shift(offset);
    }
    state.selectionOffsetPage(select_, pageOffset);
    state.dragPageIndex = select_.selectResult.pageIndex;
    state.moveOffset = offset;
    state.onDrawEnd(ScaleEndDetails());
  }

  void changeColor(int page, Color color) {
    select(page);
    tester.widget<Toolbar>(find.byType(Toolbar)).setColor(color);
  }

  EditorImage newImage(int page) => PngEditorImage(
    id: state.coreInfo.nextImageId++,
    assetCache: state.coreInfo.assetCache,
    extension: '.png',
    imageProvider: MemoryImage(_png),
    pageIndex: page,
    pageSize: null,
    dstRect: const Rect.fromLTWH(10, 10, 50, 50),
    srcRect: const Rect.fromLTWH(0, 0, 50, 50),
    onMoveImage: null,
    onDeleteImage: null,
    onMiscChange: null,
  );
  static final _png = File('assets/icon/icon.png').readAsBytesSync();

  void addImage(int page) {
    state.createPage(page);
    final image = newImage(page);
    images(page).add(image);
    state.history.recordChange(HistoricAdd(strokes: [], images: [image]));
  }

  void addTextBox(int page, String text) {
    state.createPage(page);
    state.textBoxes
      ..tapEmpty(state.coreInfo.pages[page], page, const Offset(300, 300))
      ..textController!.text = text
      ..finish();
  }

  void type(int page, String text) {
    state.createPage(page);
    final document = state.coreInfo.pages[page].quill.controller.document;
    // quill merges what is typed quickly into one step, but the editor doesn't
    document.history.lastRecorded = 0;
    document.insert(0, text);
  }

  /// Adds or removes a bookmark.
  void bookmark(int index) {
    state.createPage(index);
    final page = state.coreInfo.pages[index];
    final after = page.bookmark == null ? const PageBookmark() : null;
    state.history.recordChange(
      HistoricBookmarkChange(page: page, before: page.bookmark, after: after),
    );
    page.bookmark = after;
  }

  /// Drags a page in the page manager.
  Future<void> reorder(int from, int to) async {
    if (find.byType(ReorderableListView).evaluate().isEmpty) {
      await tester.tap(find.byIcon(Icons.grid_view));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
    await step(
      () => tester
          .widget<ReorderableListView>(find.byType(ReorderableListView))
          .onReorderItem!(from, to),
    );
  }

  Future<void> randomStep(Random random) async {
    final pages = state.coreInfo.pages;
    if (random.nextInt(5) < 2) {
      // the oldest changes are forgotten
      final undos = random.nextInt(6);
      for (var i = 0; i < undos && state.history.canUndo; i++) await _undo();
      final redos = random.nextInt(6);
      for (var i = 0; i < redos && state.history.canRedo; i++) await _redo();
      return;
    }

    final page = random.nextInt(pages.length);
    final other = random.nextInt(pages.length);
    final hasStrokes = pages[page].strokes.isNotEmpty;
    switch (random.nextInt(18)) {
      case 0 || 1 || 2:
        await step(() => draw(page));
      case 3 || 4:
        await step(() => erase(page));
      case 5:
        await step(() => addImage(page));
      case 6:
        if (images(page).isEmpty) return;
        await step(() => state.onDeleteImage(images(page).first));
      case 7:
        await step(() => addTextBox(page, 'box $page'));
      case 8:
        await step(() => type(page, 'text '));
      case 9 || 10:
        final down = random.nextBool();
        if (!hasStrokes || (down ? page + 1 >= pages.length : page == 0)) {
          return;
        }
        await step(() => moveStroke(page, down ? 1 : -1));
      case 11:
        if (!hasStrokes) return;
        await step(() => changeColor(page, Colors.primaries[page % 18]));
      case 12:
        await step(() => state.insertPageAfter(page));
      case 13:
        if (pages.length > 12) return;
        await step(() => manager.duplicatePage(page));
      case 14:
        await step(() => manager.deletePage(page));
      case 15:
        if (page != other) await reorder(page, other);
      case 16:
        await step(() => manager.clearPage(page));
      case 17:
        await step(() => bookmark(page));
    }
  }
}
