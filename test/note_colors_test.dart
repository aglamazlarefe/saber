import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/components/toolbar/color_bar.dart';
import 'package:saber/components/toolbar/toolbar.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/note_colors.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:sbn/tool_id.dart';

import 'utils/test_mock_channel_handlers.dart';

const _red = Color(0xFFAA0000);
const _green = Color(0xFF00AA00);
const _blue = Color(0xFF0000AA);

String _str(Color color) => color.toARGB32().toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockPrinting();
  setupMockWindowManager();
  FlavorConfig.setup();

  setUp(() async {
    await FileManager.init();
    stows.pinnedColors.value = [];
    stows.lastHighlighterColor.value = Colors.yellow.toARGB32();
  });

  group('NoteColors storage', () {
    test('round trip', () async {
      final coreInfo = EditorCoreInfo(filePath: '/note-colors');
      coreInfo.colors.pens[ToolId.fountainPen] = _red;
      coreInfo.colors.recent
        ..save(_red)
        ..save(_blue)
        ..save(_red);

      final loaded = await _reload(coreInfo);
      expect(loaded.colors.colorOf(.fountainPen).toARGB32(), _red.toARGB32());
      expect(loaded.colors.colorOf(.pencil), Colors.black);
      expect(loaded.colors.recent.positioned, [_str(_blue), _str(_red)]);
      expect(loaded.colors.recent.chronological, [_str(_blue), _str(_red)]);
      expect(loaded.copyWith().colors, same(loaded.colors));
    });

    test('old notes start from the defaults', () async {
      final coreInfo = await EditorCoreInfo.loadFromFileContents(
        jsonString: '{"v":19,"ni":0,"p":"none","z":[]}',
        path: '/old-note',
        onlyFirstPage: false,
      );
      expect(coreInfo.colors.colorOf(.fountainPen), Colors.black);
      expect(
        coreInfo.colors.colorOf(.highlighter),
        Colors.yellow.withAlpha(Highlighter.alpha),
      );
      expect(coreInfo.colors.recent.positioned, isEmpty);
    });

    test('defaults are omitted', () {
      final coreInfo = EditorCoreInfo(filePath: '/note-colors');
      expect(coreInfo.toJson().$1.containsKey('col'), isFalse);

      coreInfo.colors.pens[ToolId.pencil] = Colors.black;
      expect(coreInfo.toJson().$1.containsKey('col'), isFalse);

      coreInfo.colors.pens[ToolId.pencil] = _red;
      expect(coreInfo.toJson().$1['col'], {
        'pens': {'Pencil': _red.toARGB32()},
      });
    });

    test('invalid values are ignored', () {
      for (final json in <Object?>[
        null,
        'text',
        {'pens': 3, 'recent': 'text'},
        {
          'pens': {'fountainPen': 'red', 'Pencil': null, 'unknown': 1},
          'recent': [1, 'text'],
        },
      ]) {
        expect(NoteColors.fromJson(json).toJson(), isNull, reason: '$json');
      }

      final colors = NoteColors.fromJson({
        'recent': [_str(_red), _str(_red), _str(_blue)],
        'oldest': [_str(_green), _str(_red)],
      });
      expect(colors.recent.positioned, [_str(_red), _str(_blue)]);
      expect(colors.recent.chronological, [_str(_blue), _str(_red)]);
    });

    test('recent colors are separate, pinned colors are shared', () {
      final first = NoteColors();
      final second = NoteColors();

      first.recent.save(_red);
      expect(second.recent.positioned, isEmpty);

      ColorBar.toggleColorPinned(_str(_red), first.recent);
      expect(first.recent.positioned, isEmpty);
      second.recent.save(_red);
      expect(second.recent.positioned, isEmpty);
    });
  });

  test('the highlighter starts at 30 and its size is remembered', () {
    expect(stows.lastHighlighterOptions.defaultValue.size, 30);

    final highlighter = Highlighter();
    final original = highlighter.options.size;
    addTearDown(() => Highlighter.setSizeOf(highlighter, original));
    Highlighter.setSizeOf(highlighter, 70);
    expect(Highlighter().options.size, 70);
  });

  group('Editor note colors', () {
    testWidgets('only the highlighter color is shared between notes', (
      tester,
    ) async {
      await _pumpEditors(tester, ['/colors-a']);
      final a = _state(tester, '/colors-a');
      _toolbar(tester, '/colors-a').setColor(_red);
      _toolbar(tester, '/colors-a').setTool(Highlighter.currentHighlighter);
      _toolbar(tester, '/colors-a').setColor(_green);
      await tester.pumpAndSettle();

      // the second editor is initialised while the first is still alive
      await _pumpEditors(tester, ['/colors-a', '/colors-b']);
      final b = _state(tester, '/colors-b');
      expect(b.coreInfo.colors.toJson(), isNull);
      expect(Pen.currentPen.color, Colors.black);
      expect(
        Highlighter.currentHighlighter.color.toARGB32(),
        _green.withAlpha(Highlighter.alpha).toARGB32(),
      );

      _toolbar(tester, '/colors-b').setTool(Pen.currentPen);
      _toolbar(tester, '/colors-b').setColor(_blue);
      await tester.pumpAndSettle();

      // dispose the first editor late
      await _pumpEditors(tester, ['/colors-b']);
      expect(Pen.currentPen.color.toARGB32(), _blue.toARGB32());
      expect(b.coreInfo.colors.recent.positioned, [_str(_blue)]);
      expect(a.coreInfo.colors.recent.positioned, [_str(_green), _str(_red)]);
      expect(
        a.coreInfo.colors.colorOf(.ballpointPen).toARGB32(),
        _red.toARGB32(),
      );
      expect(a.savingState.value, SavingState.saved);
      expect(b.savingState.value, SavingState.saved);

      // a new pen of another type uses this note's color for that type
      _toolbar(tester, '/colors-b').setTool(Pen.fountainPen());
      await tester.pumpAndSettle();
      expect(Pen.currentPen.color, Colors.black);
      _toolbar(tester, '/colors-b').setTool(Pen.ballpointPen());
      await tester.pumpAndSettle();
      expect(Pen.currentPen.color.toARGB32(), _blue.toARGB32());
    });

    testWidgets('strokes use the color of their note', (tester) async {
      // one at a time, since loading editors share a placeholder page
      await _pumpEditors(tester, ['/colors-c']);
      await _pumpEditors(tester, ['/colors-c', '/colors-d']);
      final d = _state(tester, '/colors-d');
      _toolbar(tester, '/colors-d').setColor(_blue);
      await tester.pumpAndSettle();
      _toolbar(tester, '/colors-c').setColor(_red);
      await tester.pumpAndSettle();
      // the pen is shared, and was last used by the other note
      expect(Pen.currentPen.color.toARGB32(), _red.toARGB32());

      await tester.timedDrag(
        find.byKey(const ValueKey('/colors-d')),
        const Offset(50, 0),
        const Duration(milliseconds: 100),
      );
      await tester.pump();
      d.cancelAutosaveAndMarkSaved();

      expect(
        d.coreInfo.pages.first.strokes.single.color.toARGB32(),
        _blue.toARGB32(),
      );
      await tester.pumpAndSettle();
    });
  });
}

Future<EditorCoreInfo> _reload(EditorCoreInfo coreInfo) {
  final (bson, _) = coreInfo.saveToBinary(currentPageIndex: null);
  return EditorCoreInfo.loadFromFileContents(
    bsonBytes: bson,
    path: coreInfo.filePath,
    onlyFirstPage: false,
  );
}

/// Shows editors on top of each other, as if several notes were open.
Future<void> _pumpEditors(WidgetTester tester, List<String> paths) async {
  await tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        home: Stack(
          fit: StackFit.expand,
          children: [
            for (final path in paths) Editor(key: ValueKey(path), path: path),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

EditorState _state(WidgetTester tester, String path) =>
    tester.state<EditorState>(find.byKey(ValueKey(path)));

Toolbar _toolbar(WidgetTester tester, String path) => tester.widget<Toolbar>(
  find.descendant(
    of: find.byKey(ValueKey(path)),
    matching: find.byType(Toolbar),
  ),
);
