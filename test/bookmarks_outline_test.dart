import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/components/canvas/_asset_cache.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/components/canvas/pencil_shader.dart';
import 'package:saber/components/editor/navigation_panel.dart';
import 'package:saber/components/toolbar/editor_page_manager.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_bookmark.dart';
import 'package:saber/data/editor/pdf_outlines.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

EditorPage _pdfPage(String path, int pdfPage) => EditorPage(
  backgroundImage: PdfEditorImage(
    id: pdfPage,
    assetCache: AssetCache(),
    pdfBytes: null,
    pdfFile: File(path),
    pdfPage: pdfPage,
    pageIndex: 0,
    pageSize: EditorPage.defaultSize,
    naturalSize: const Size(100, 140),
    onMoveImage: null,
    onDeleteImage: null,
    onMiscChange: null,
  ),
);

PdfOutlineNode _node(
  String title,
  int? pageNumber, [
  List<PdfOutlineNode> children = const [],
]) => PdfOutlineNode(
  title: title,
  dest: pageNumber == null ? null : PdfDest(pageNumber, .fit, null),
  children: children,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockPrinting();
  setupMockWindowManager();
  FlavorConfig.setup();

  setUpAll(PencilShader.init);
  setUp(FileManager.init);

  group('Bookmark format', () {
    Future<EditorCoreInfo> load(Map<String, dynamic> json) =>
        EditorCoreInfo.loadFromFileContents(
          bsonBytes: BsonCodec.serialize(json).byteList,
          path: '/bookmarks',
          onlyFirstPage: false,
        );

    test('round trip', () async {
      final note = EditorCoreInfo(filePath: '/bookmarks')
        ..pages = [
          EditorPage(bookmark: const PageBookmark()),
          EditorPage(),
          EditorPage(bookmark: const PageBookmark('Türev ğüşıöç')),
        ];
      final (json, _) = note.toJson();
      expect((json['z'] as List)[1], isNot(contains('bm')));

      final loaded = await load(json);
      expect(loaded.pages.map((page) => page.bookmark?.name), [
        '',
        null,
        'Türev ğüşıöç',
      ]);
    });

    test('odd values still open', () async {
      for (final (odd, expected) in [
        ('nonsense', null),
        (5, null),
        ([1], null),
        ({'n': 5, 'later': true}, const PageBookmark()),
      ]) {
        final (json, _) = (EditorCoreInfo(
          filePath: '/bookmarks',
        )..pages = [EditorPage()]).toJson();
        ((json['z'] as List).single as Map)['bm'] = odd;
        final loaded = await load(json);
        expect(loaded.readOnly, isFalse);
        expect(loaded.pages.first.bookmark, expected);
      }
    });
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  group('Editor', () {
    Future<EditorState> pumpEditor(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            localizationsDelegates: const [
              ...GlobalMaterialLocalizations.delegates,
              FlutterQuillLocalizations.delegate,
            ],
            home: Editor(),
          ),
        ),
      );
      await settle(tester);
      final state = tester.state<EditorState>(find.byType(Editor));
      addTearDown(state.cancelAutosaveAndMarkSaved);
      return state;
    }

    testWidgets('a bookmark stays with its page', (tester) async {
      final state = await pumpEditor(tester);
      final page = state.coreInfo.pages.first;
      final add = find.byTooltip(t.editor.navigation.addBookmark);
      final remove = find.byTooltip(t.editor.navigation.removeBookmark);

      await tester.tap(add);
      await settle(tester);
      expect(page.bookmark, const PageBookmark());
      expect(remove, findsOneWidget);
      expect(state.history.isCurrentStateSaved, isFalse);

      EditorPageManager manager() =>
          state.pageManager(state.context) as EditorPageManager;
      List<int> bookmarked() => [
        for (final (index, page) in state.coreInfo.pages.indexed)
          if (page.bookmark != null) index,
      ];

      state.insertPageAfter(-1);
      expect(bookmarked(), [1]);
      manager().duplicatePage(1);
      expect(bookmarked(), [1], reason: 'The copy is not bookmarked');
      manager().deletePage(0);
      expect(bookmarked(), [0]);
      manager().deletePage(0);
      expect(bookmarked(), isEmpty);

      state.undo(); // delete
      expect(bookmarked(), [0]);
      expect(state.coreInfo.pages.first, page);
      state.undo(); // delete
      expect(bookmarked(), [1]);

      // like dragging in the page manager
      final pages = state.coreInfo.pages;
      pages.add(pages.removeAt(1));
      expect(bookmarked(), [pages.length - 1]);
      pages.insert(1, pages.removeLast());

      state.undo(); // duplicate
      state.undo(); // insert
      expect(bookmarked(), [0]);
      state.undo(); // bookmark
      expect(bookmarked(), isEmpty);
      state.redo();
      expect(bookmarked(), [0]);

      await settle(tester);
      await tester.tap(remove);
      await settle(tester);
      expect(page.bookmark, isNull);
      state.cancelAutosaveAndMarkSaved();
    });

    testWidgets('an empty bookmarked page is not cleaned up', (tester) async {
      final state = await pumpEditor(tester);
      state.insertPageAfter(0);
      state.coreInfo.pages.last.bookmark = const PageBookmark();
      state.removeExcessPages();
      expect(state.coreInfo.pages, hasLength(2));
      state.cancelAutosaveAndMarkSaved();
    });

    testWidgets('the panel jumps to bookmarks and page numbers', (
      tester,
    ) async {
      final state = await pumpEditor(tester);
      for (var i = 0; i < 3; i++) state.insertPageAfter(0);
      state.coreInfo.pages[2].bookmark = const PageBookmark('Formulas');
      await settle(tester);

      final open = find.byTooltip(t.editor.navigation.title);
      await tester.tap(open);
      await settle(tester);
      await tester.tap(find.text('Formulas'));
      await settle(tester);
      expect(find.byType(NavigationPanel), findsNothing);
      expect(state.currentPageIndex, 2);
      // the button follows the current page
      expect(
        find.byTooltip(t.editor.navigation.removeBookmark),
        findsOneWidget,
      );

      await tester.tap(open);
      await settle(tester);
      final field = find.descendant(
        of: find.byType(NavigationPanel),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, '9');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await settle(tester);
      expect(
        find.text(t.editor.navigation.pageRange(total: 4)),
        findsOneWidget,
      );
      await tester.enterText(field, '2');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await settle(tester);
      expect(state.currentPageIndex, 1);

      await tester.tap(open);
      await settle(tester);
      await tester.tap(find.text(t.editor.navigation.contents));
      await settle(tester);
      expect(find.text(t.editor.navigation.noPdf), findsOneWidget);
      state.cancelAutosaveAndMarkSaved();
    });
  });

  group('PDF outlines', () {
    test('pages are found where they are now', () {
      final a = [for (var i = 0; i < 3; i++) _pdfPage('a.pdf', i)];
      final b = _pdfPage('b.pdf', 0);
      // reordered, a page inserted, and page 2 of a.pdf deleted
      final indices = PdfOutlines.pageIndices([
        b,
        a[2],
        EditorPage(),
        a[0],
        _pdfPage('a.pdf', 0),
      ]);
      final pdfA = PdfOutlines.pdfOf(
        a.first.backgroundImage! as PdfEditorImage,
      );
      final pdfB = PdfOutlines.pdfOf(b.backgroundImage! as PdfEditorImage);
      expect(indices[(pdfA, 0)], 3);
      expect(indices[(pdfA, 1)], isNull);
      expect(indices[(pdfA, 2)], 1);
      expect(indices[(pdfB, 0)], 0);
    });

    test('each PDF is loaded once, unless it failed', () async {
      final loads = <String>[];
      var fail = true;
      final outlines = PdfOutlines(
        EditorCoreInfo(filePath: '/outlines')
          ..pages = [
            _pdfPage('a.pdf', 0),
            _pdfPage('b.pdf', 0),
            _pdfPage('a.pdf', 1),
          ],
        load: (image) async {
          final path = image.pdfFile!.path;
          loads.add(path);
          if (path == 'b.pdf' && fail) throw Exception('test');
          return [_node(path, 1)];
        },
      );
      expect(loads, isEmpty);

      final first = await outlines.load();
      expect(first.map((outline) => outline.nodes?.single.title), [
        'a.pdf',
        null,
      ]);
      fail = false;
      final second = await outlines.load();
      expect(second.last.nodes?.single.title, 'b.pdf');
      await outlines.load();
      expect(loads, ['a.pdf', 'b.pdf', 'b.pdf']);
    });

    testWidgets('nested entries open, and deleted pages are disabled', (
      tester,
    ) async {
      final jumps = <int>[];
      final page = _pdfPage('a.pdf', 4);
      final pdfA = PdfOutlines.pdfOf(page.backgroundImage! as PdfEditorImage);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Material(
              child: PdfOutlineList(
                outlines: [
                  (
                    pdf: pdfA,
                    nodes: [
                      _node('Unit 1', null, [_node('Reading', 5)]),
                      _node('Unit 2', 2),
                    ],
                  ),
                  (pdf: 'b.pdf', nodes: const []),
                ],
                pages: [EditorPage(), page],
                goTo: jumps.add,
              ),
            ),
          ),
        ),
      );

      expect(find.text(t.editor.navigation.pdf(n: 1)), findsOneWidget);
      expect(find.text(t.editor.navigation.pdf(n: 2)), findsOneWidget);
      expect(find.text(t.editor.navigation.noContents), findsOneWidget);
      expect(find.text('Reading'), findsNothing);

      await tester.tap(find.text('Unit 1'));
      await settle(tester);
      await tester.tap(find.text('Reading'));
      await tester.tap(find.text('Unit 2'));
      await settle(tester);
      expect(jumps, [1]);
      final deleted = tester.widget<ListTile>(
        find.ancestor(of: find.text('Unit 2'), matching: find.byType(ListTile)),
      );
      expect(deleted.enabled, isFalse);

      await tester.tap(find.byIcon(Icons.expand_more));
      await settle(tester);
      expect(find.text('Reading'), findsNothing);
    });
  });
}
