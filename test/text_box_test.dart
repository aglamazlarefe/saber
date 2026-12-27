import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/text_box/text_box_controller.dart';
import 'package:saber/components/canvas/text_box/text_box_controls.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/text_box.dart';
import 'package:saber/data/flavor_config.dart';

import 'utils/test_mock_channel_handlers.dart';

const _box = TextBox(
  id: 3,
  position: Offset(100, 700),
  width: 400,
  text: 'ğ ü ş ı ö ç İ',
  fontSize: 32,
  color: Color(0xFF1565C0),
  bold: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  group('TextBox serialisation', () {
    test('round trip through bson', () async {
      final coreInfo = EditorCoreInfo(filePath: '/textBoxRoundTrip');
      coreInfo.pages = [
        EditorPage(textBoxes: [_box]),
      ];
      final (bson, _) = coreInfo.saveToBinary(currentPageIndex: 0);

      final loaded = await EditorCoreInfo.loadFromFileContents(
        bsonBytes: bson,
        path: '/textBoxRoundTrip',
        onlyFirstPage: false,
      );

      expect(loaded.readOnly, isFalse);
      expect(loaded.pages, hasLength(2), reason: 'Adds an empty last page');
      expect(loaded.pages.first.textBoxes.single.toJson(), _box.toJson());
      expect(loaded.pages.last.textBoxes, isEmpty);
    });

    test('pages without boxes have no new key', () {
      final coreInfo = EditorCoreInfo(filePath: '');
      coreInfo.pages = [
        EditorPage(textBoxes: [_box.copyWith(text: '  \n')]),
      ];
      final (json, _) = coreInfo.toJson();
      expect((json['z'] as List).single, {'w': 1000.0, 'h': 1400.0});
      expect(BsonCodec.serialize(json).byteList, isNotEmpty);
    });

    test('tolerates missing and odd values', () {
      expect(TextBox.parseList(null), isEmpty);
      expect(TextBox.parseList('nonsense'), isEmpty);

      final boxes = TextBox.parseList([
        'nonsense',
        {'x': 1},
        {'t': 5},
        {'t': 'first'},
        {
          't': 'second',
          'id': 0,
          'x': double.nan,
          'w': -5,
          's': 'big',
          'c': 'no',
        },
      ]);
      expect(boxes.map((box) => box.text), ['first', 'second']);
      expect(boxes.map((box) => box.id).toSet(), hasLength(2));
      expect(boxes.last.position, Offset.zero);
      expect(boxes.last.width, TextBox.minWidth);
      expect(boxes.last.fontSize, 28);
      expect(boxes.last.color, TextBox.defaultColor);
      expect(boxes.last.bold, isFalse);
    });
  });

  group('EditorPage with text boxes', () {
    test('is not empty, unless the boxes are blank', () {
      expect(EditorPage(textBoxes: [_box]).isEmpty, isFalse);
      expect(EditorPage(textBoxes: [_box.copyWith(text: ' ')]).isEmpty, isTrue);
    });

    test('preview height includes boxes', () {
      final page = EditorPage(textBoxes: [_box]);
      expect(page.previewHeight(lineHeight: 40), greaterThan(700 + 140));
    });

    test('copies keep boxes', () {
      final page = EditorPage(textBoxes: [_box]);
      expect(page.copyWith().textBoxes, [_box]);

      final clone = page.cloneForRasterization();
      expect(clone.textBoxes, [_box]);
      clone.disposeClonedData();
    });
  });

  test('revealShift keeps the box above the keyboard', () {
    const view = Size(800, 300);
    expect(
      TextBoxControls.revealShift(const Rect.fromLTWH(100, 100, 200, 40), view),
      Offset.zero,
    );
    expect(
      TextBoxControls.revealShift(const Rect.fromLTWH(100, 500, 200, 40), view),
      const Offset(0, -248),
    );
  });

  group('TextBoxController', () {
    late EditorHistory history;
    late EditorPage page;
    late TextBoxController controller;

    setUp(() {
      TextBoxController.lastStyle = TextBoxController.defaultStyle;
      history = EditorHistory();
      page = EditorPage();
      controller = TextBoxController(
        history: () => history,
        lineHeight: () => 40,
        isReadOnly: () => false,
        createPage: (_) {},
        removeExcessPages: () {},
        onChanged: () {},
        onEditingStarted: () {},
      );
    });

    HistoricTextBoxChange lastChange() =>
        history.peekUndo() as HistoricTextBoxChange;

    void type(String text) => controller.textController!.text = text;

    test('a box left empty disappears without a history item', () {
      controller.tapEmpty(page, 0, const Offset(300, 300));
      expect(page.textBoxes, hasLength(1));
      expect(page.hasActiveTextBox, isTrue);

      controller.tapEmpty(page, 0, const Offset(100, 100));
      expect(page.textBoxes, isEmpty);
      expect(page.hasActiveTextBox, isFalse);
      expect(history.canUndo, isFalse);
    });

    test('typing is one history item per editing session', () {
      controller.tapEmpty(page, 0, const Offset(300, 300));
      type('a');
      type('ab');
      controller.finish();

      expect(lastChange().before, isNull);
      expect(lastChange().after!.text, 'ab');
      history.undo();
      expect(history.canUndo, isFalse);

      controller.edit(page, 0, page.textBoxes.single);
      type('abc');
      type('abcd');
      controller.finish();
      expect(lastChange().before!.text, 'ab');
      expect(lastChange().after!.text, 'abcd');
    });

    test('move, resize and restyle are separate items', () {
      controller.tapEmpty(page, 0, const Offset(300, 300));
      type('text');

      controller.startDrag();
      controller.moveBy(const Offset(10, 20));
      controller.endDrag();
      expect(
        lastChange().after!.position,
        lastChange().before!.position + const Offset(10, 20),
      );

      controller.startDrag();
      controller.resizeBy(-100);
      controller.endDrag();
      expect(lastChange().before!.width, 600);
      expect(lastChange().after!.width, 500);

      controller.restyle(bold: true);
      expect(lastChange().before!.bold, isFalse);
      expect(lastChange().after!.bold, isTrue);
    });

    test('a box cannot be moved off the page', () {
      controller.tapEmpty(page, 0, const Offset(300, 300));
      controller.startDrag();
      controller.moveBy(const Offset(-5000, -5000));
      expect(page.textBoxes.single.position, Offset.zero);
      controller.moveBy(const Offset(5000, 5000));
      expect(page.textBoxes.single.position.dx, 400);
      expect(page.textBoxes.single.position.dy, lessThan(1400));
      controller.endDrag();
    });

    test('new boxes reuse the last style', () {
      controller.tapEmpty(page, 0, const Offset(300, 300));
      controller.changeFontSize(1);
      controller.restyle(color: const Color(0xFFD32F2F), bold: true);
      controller.finish();

      controller.tapEmpty(page, 0, const Offset(300, 600));
      expect(controller.activeBox!.fontSize, 32);
      expect(controller.activeBox!.color, const Color(0xFFD32F2F));
      expect(controller.activeBox!.bold, isTrue);
    });

    test('delete records the removed box', () {
      controller.tapEmpty(page, 0, const Offset(300, 300));
      type('gone');
      controller.delete();

      expect(page.textBoxes, isEmpty);
      expect(lastChange().before!.text, 'gone');
      expect(lastChange().after, isNull);
      expect(lastChange().reverse().after!.text, 'gone');
    });
  });
}
