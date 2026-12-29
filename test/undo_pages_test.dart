import 'dart:io';
import 'dart:math';

import 'package:flutter_quill/flutter_quill.dart'
    show Attribute, FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/canvas.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/components/toolbar/editor_bottom_sheet.dart';
import 'package:saber/components/toolbar/editor_page_manager.dart';
import 'package:saber/components/toolbar/toolbar.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_bookmark.dart';
import 'package:saber/data/editor/tape_tool.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/data/tools/shape_pen.dart';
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

  group('background image', () {
    testWidgets('can be set, replaced and removed', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.addImage(0));
      final first = note.images(0).single;
      await note.step(() => note.setBackground(0, first));
      expect(note.state.coreInfo.pages.first.backgroundImage, first);
      expect(note.images(0), isEmpty);

      note.state.undo();
      expect(note.images(0), [first]);
      expect(note.state.coreInfo.pages.first.backgroundImage, isNull);
      note.state.redo();

      await note.step(() => note.addImage(0));
      await note.step(() => note.setBackground(0, note.images(0).single));
      expect(note.images(0), [first]);
      await note.showFirstPage();
      await note.step(note.sheet.removeBackgroundImage);
      expect(note.images(0), hasLength(2));
      await note.undoAndRedoAll();
      while (note.state.history.canUndo) note.state.undo();
      expect(note.snapshot(), isEmpty);
      while (note.state.history.canRedo) note.state.redo();
      expect(note.images(0), hasLength(2));
      await note.close();
    });

    testWidgets('can be deleted from the menu', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.addImage(0));
      final image = note.images(0).single;
      await note.step(() => note.setBackground(0, image));
      note.state.cancelAutosaveAndMarkSaved();
      await note.step(() => note.state.onDeleteImage(image));
      expect(note.snapshot(), isEmpty);
      expect(note.state.history.isCurrentStateSaved, isFalse);
      await note.undoAndRedoAll();
      await note.close();
    });

    testWidgets('a deleted selection does not bring it back twice', (
      tester,
    ) async {
      final note = await _Note.open(tester);
      await note.step(() => note.addImage(0));
      final image = note.images(0).single;
      note.selectImage(0, image);
      await note.step(() => note.setBackground(0, image));
      await note.step(note.toolbar.deleteSelection);
      await note.undoAndRedoAll();
      await note.close();
    });
  });

  group('an accidental touch', () {
    testWidgets('that recorded nothing leaves the note alone', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.draw(0));
      await note.accidentalTouch(() => note.erase(1));
      await note.step(() => note.addImage(1));
      await note.accidentalTouch(() => note.erase(1));
      await note.step(() => note.state.insertPageAfter(0));
      await note.accidentalTouch(() => note.erase(1));
      await note.undoAndRedoAll();
      await note.close();
    });

    testWidgets('is undone, and redo is possible again', (tester) async {
      for (final whole in [true, false]) {
        stows.eraserWholeStrokes.value = whole;
        final note = await _Note.open(tester);
        await note.step(() => note.draw(0));
        await note.accidentalTouch(() => note.erase(0));
        await note.step(() => note.draw(1));
        await note.accidentalTouch(() => note.erase(1));
        note.state.undo();
        expect(note.state.history.canRedo, isTrue);
        await note.accidentalTouch(() => note.draw(0));
        await note.accidentalTouch(() => note.erase(0));
        await note.accidentalTouch(() => note.erase(1));
        note.state.redo();
        await note.undoAndRedoAll();
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('does not bring back a redo that was over', (tester) async {
      final note = await _Note.open(tester);
      note.draw(0);
      note.state.undo();
      note.draw(0);
      expect(note.state.history.canRedo, isFalse);
      await note.accidentalTouch(() => note.draw(0));
    });

    testWidgets('of a real pinch', (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.draw(0));
      await note.step(() => note.addImage(0));
      await note.showFirstPage();
      final before = note.snapshot();
      final box = note.state.coreInfo.pages.first.renderBox!;

      Future<void> pinch(Tool tool, Offset start) async {
        note.state.currentTool = tool;
        final position = box.localToGlobal(start);
        final first = await tester.startGesture(position, pointer: 7);
        for (var i = 0; i < 4; i++) {
          await first.moveBy(const Offset(15, 0));
        }
        final second = await tester.startGesture(
          position + const Offset(0, 100),
          pointer: 8,
        );
        for (var i = 0; i < 4; i++) {
          await first.moveBy(const Offset(0, -10));
          await second.moveBy(const Offset(0, 10));
        }
        await first.up();
        await second.up();
        await tester.pumpAndSettle();
        expect(note.snapshot(), before, reason: '$tool');
        await note.showFirstPage();
      }

      await pinch(Eraser(), const Offset(500, 600)); // nothing there
      await pinch(Eraser(), const Offset(190, 105)); // on the stroke
      await pinch(Pen.currentPen, const Offset(500, 600));
      await pinch(ShapePen(), const Offset(500, 600));
      await pinch(TapeTool.currentTape, const Offset(500, 600));
      await note.undoAndRedoAll();
      await note.close();
    });
  });

  group('text', () {
    testWidgets('typed quickly is undone in one step', (tester) async {
      final note = await _Note.open(tester);
      await note.typeFast(0, 'abc');
      await note.undoAll();
      note.state.redo();
      expect(note.text(0), 'abc');
      expect(note.state.history.canRedo, isFalse);
    });

    testWidgets('typed and deleted again leaves nothing to undo', (
      tester,
    ) async {
      final note = await _Note.open(tester);
      await note.step(() => note.type(0, 'one '));
      await note.step(() => note.draw(0));
      note.state.cancelAutosaveAndMarkSaved();
      final document = note.state.coreInfo.pages.first.quill.controller.document
        ..insert(0, 'x');
      await tester.idle();
      expect(note.state.history.isCurrentStateSaved, isFalse);
      document.delete(0, 1);
      await tester.idle();
      expect(note.state.history.isCurrentStateSaved, isTrue);
      document.insert(0, 'y');
      await tester.idle();
      expect(note.state.history.isCurrentStateSaved, isFalse);
      note.state.undo();
      expect(note.text(0), 'one');
      expect(note.strokeCounts.first, 1);
      note.state.undo();
      expect(note.text(0), 'one');
      expect(note.strokeCounts.first, 0);
      note.state.undo();
      expect(note.snapshot(), isEmpty);
    });

    testWidgets('typed quickly between strokes and on two pages', (
      tester,
    ) async {
      final note = await _Note.open(tester);
      await note.typeFast(0, 'ab');
      note.draw(0);
      await note.typeFast(0, 'cd');
      await note.typeFast(1, 'ef');
      await note.typeFast(0, 'gh');
      note.state.insertPageAfter(-1);
      await note.typeFast(1, 'ij');
      await note.undoAll();
    });

    testWidgets('gets back its formatting', (tester) async {
      final note = await _Note.open(tester);
      final controller = note.state.coreInfo.pages.first.quill.controller;
      final document = controller.document;
      final states = [document.toDelta()];
      Future<void> change(void Function() change) async {
        document.history.lastRecorded = 0;
        change();
        await tester.idle();
        states.add(document.toDelta());
      }

      await change(() => document.insert(0, 'first\nsecond\nthird'));
      await change(() => document.format(2, 8, Attribute.bold));
      await change(() => document.format(6, 1, Attribute.ul));
      // e.g. a word replaced by the keyboard
      await change(() => controller.replaceText(1, 7, 'çok', null));
      await change(() => document.delete(2, 6));
      for (var round = 0; round < 2; round++) {
        for (final state in states.reversed.skip(1)) {
          note.state.undo();
          await tester.idle();
          expect(document.toDelta(), state);
        }
        expect(note.state.history.canUndo, isFalse);
        for (final state in states.skip(1)) {
          note.state.redo();
          await tester.idle();
          expect(document.toDelta(), state);
        }
        expect(note.state.history.canRedo, isFalse);
      }
    });

    testWidgets("isn't undone twice by a keyboard shortcut", (tester) async {
      final note = await _Note.open(tester);
      await note.step(() => note.type(0, 'one '));
      await note.step(() => note.type(0, 'two '));
      final controller = note.state.coreInfo.pages.first.quill.controller;
      note.state.undo();
      // the text editor has its own Ctrl+Z
      controller.undo();
      await tester.idle();
      expect(note.text(0), 'one');
      note.state.redo();
      controller.redo();
      await tester.idle();
      expect(note.text(0), 'two one');
      await note.undoAndRedoAll();
    });
  });

  testWidgets('a reloaded note has no history', (tester) async {
    final note = await _Note.open(tester);
    note.draw(0);
    note.draw(0);
    note.addImage(0);
    note.select(0);
    final state = note.state;
    await tester.runAsync(() async {
      state.autosaveAfterDelay();
      await state.saveToFile();
    });
    note.draw(0); // not saved
    expect(state.history.isCurrentStateSaved, isFalse);
    await tester.runAsync(() => state.reload(state.coreInfo.filePath));
    await tester.pump();
    expect(note.strokeCounts.first, 2);
    expect(state.history.isCurrentStateSaved, isTrue);
    expect(state.savingState.value, SavingState.saved);
    expect(Select.currentSelect.doneSelecting, isFalse);

    final before = note.snapshot();
    while (state.history.canUndo) state.undo();
    expect(note.snapshot(), before);
    note.draw(0);
    expect(state.history.isCurrentStateSaved, isFalse);
    state.undo();
    expect(note.snapshot(), before);
    expect(state.history.isCurrentStateSaved, isTrue);
    await note.close();
  });

  testWidgets('copies of images are moved like copies of strokes', (
    tester,
  ) async {
    final note = await _Note.open(tester);
    await note.step(() => note.addImage(0));
    note.selectImage(0, note.images(0).single);
    await note.step(note.toolbar.duplicateSelection);
    final [original, copy] = note.images(0);
    expect(original.dstRect, const Rect.fromLTWH(10, 10, 50, 50));
    expect(copy.dstRect, original.dstRect.shift(const Offset(25, -25)));
    await note.undoAndRedoAll();
    await note.close();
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

  EditorBottomSheet get sheet =>
      state.bottomSheet(state.context) as EditorBottomSheet;

  Toolbar get toolbar => tester.widget(find.byType(Toolbar));

  String text(int page) =>
      state.coreInfo.pages[page].quill.controller.document.toPlainText().trim();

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
    final after = state.history.lastChange;
    if (identical(after, before)) return;
    if (before is HistoricQuillChange &&
        after is HistoricQuillChange &&
        identical(before.quillChange.before, after.quillChange.before)) {
      // typed right after the last change, so it's part of that
      _snapshots[_current] = snapshot();
      return;
    }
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

  /// The scroll position is remembered between notes, and so between tests.
  Future<void> showFirstPage() async {
    state.transformationControllerForTest.value = Matrix4.identity();
    final jump = state.jumpToPage(0);
    await tester.pump();
    await jump;
    await tester.pumpAndSettle();
  }

  /// Undoes everything, and checks that each step does something.
  Future<void> undoAll() async {
    while (state.history.canUndo) {
      final before = snapshot();
      state.undo();
      await tester.idle();
      expect(snapshot(), isNot(before));
    }
    expect(snapshot(), isEmpty);
  }

  /// Does [touch] with one finger, which turns out to be the start of a pinch.
  Future<void> accidentalTouch(void Function() touch) async {
    final before = snapshot();
    final lastChange = state.history.lastChange;
    final couldRedo = state.history.canRedo;
    touch();
    state.isDrawGesture(ScaleStartDetails(pointerCount: 2));
    state.lastSeenPointerCount = 0;
    expect(snapshot(), before);
    expect(state.history.lastChange, same(lastChange));
    expect(state.history.canRedo, couldRedo);
    expectRightPageIndices();
  }

  /// What happens when a finger or the pen touches the screen.
  void _startTouch() {
    state.lastSeenPointerCount = 0;
    state.isDrawGesture(ScaleStartDetails(pointerCount: 1));
    state.history.canRedo = false; // as in onDrawStart
  }

  void draw(int page) {
    _startTouch();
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
    _startTouch();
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

  void selectImage(int page, EditorImage image) {
    final select = Select.currentSelect;
    state.currentTool = select;
    select.selectResult = SelectResult(
      pageIndex: page,
      strokes: [],
      images: [image],
      path: Path(),
      pageIndexStart: page,
    );
    select.doneSelecting = true;
  }

  void setBackground(int page, EditorImage image) {
    final dynamic wrapper = state.pageBuilder(state.context, page);
    (wrapper.child as Canvas).setAsBackground!(image);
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

  /// Types [text] one letter at a time, without a pause.
  Future<void> typeFast(int page, String text) async {
    state.createPage(page);
    final document = state.coreInfo.pages[page].quill.controller.document;
    for (var i = 0; i < text.length; i++) {
      document.insert(i, text[i]);
      await tester.idle();
    }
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
    switch (random.nextInt(23)) {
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
      case 18:
        if (images(page).isEmpty) return;
        await step(() => setBackground(page, images(page).first));
      case 19:
        await step(sheet.removeBackgroundImage);
      case 20:
        final background = pages[page].backgroundImage;
        if (background == null) return;
        await step(() => state.onDeleteImage(background));
      case 21:
        await accidentalTouch(
          () => random.nextBool() ? draw(page) : erase(page),
        );
      case 22:
        await step(() {
          pages[page].quill.controller.document.insert(0, 'fast ');
        });
    }
  }
}
