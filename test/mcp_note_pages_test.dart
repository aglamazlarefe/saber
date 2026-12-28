import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/inner_canvas.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_markdown.dart';
import 'package:saber/data/mcp/mcp_note_pages.dart';

import 'utils/test_mock_channel_handlers.dart';

const _sentence =
    'Şu ılık öğle güneşinde çığlık çığlığa uçuşan martılar, İstanbul '
    'Boğazı’nın **üzerinde** *süzülürken* gözden kayboldu. ';

final _texts = {
  'long paragraphs': [for (var i = 0; i < 12; i++) _sentence * (3 + i * 2)]
      .join('\n\n'),
  'one huge paragraph': _sentence * 150,
  'long words': 'Ğ' * 5000 + '\n\n${'muvaffakiyetsizleştirici' * 100}',
  'nested lists': [
    for (var i = 1; i <= 30; i++)
      '$i. Soru $i: $_sentence\n   - $_sentence\n     - [ ] ${_sentence * 2}\n'
          '       - derin ${_sentence * 2}\n         - daha derin $_sentence',
  ].join('\n'),
  'headings': [
    for (var i = 0; i < 40; i++)
      '# $_sentence\n## Alt başlık\n### Küçük başlık\nMetin\n',
  ].join('\n'),
  'a list item longer than a page': '- ${_sentence * 60}\n- son',
  'single lines': List.generate(200, (i) => 'Satır $i').join('\n'),
  'other scripts': 'שלום עולם 😀 漢字かな Ελληνικά Русский ∑∫√ ' * 160,
};

Future<void> _loadFonts() async {
  for (final (family, path) in [
    ('Neucha', 'Neucha/Neucha-Regular.ttf'),
    ('Dekko', 'Dekko/Dekko-Regular.ttf'),
  ]) {
    final bytes = File('assets/google_fonts/$path').readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();
  setUpAll(_loadFonts);

  Future<List<List<McpLine>>> paginate(
    String text, {
    int lineHeight = 40,
    TextScaler textScaler = TextScaler.noScaling,
    int maxPages = 200,
  }) => McpPaginator(
    lineHeight: lineHeight,
    textScaler: textScaler,
    maxPages: maxPages,
  ).paginate(McpMarkdown.parse(text));

  /// Shows a page like the editor does. Returns where its lines of text are.
  Future<List<Rect>> render(
    WidgetTester tester,
    EditorPage page,
    int lineHeight,
    TextScaler textScaler,
  ) async {
    final coreInfo = EditorCoreInfo(filePath: '/test')
      ..lineHeight = lineHeight
      ..pages.add(page);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [FlutterQuillLocalizations.delegate],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        home: Material(
          child: InnerCanvas(
            key: UniqueKey(),
            pageIndex: 0,
            width: page.size.width,
            height: page.size.height,
            coreInfo: coreInfo,
            currentStroke: null,
            currentStrokeDetectedShape: null,
            currentSelection: null,
            currentToolIsSelect: false,
            currentScale: 1,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final lines = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == 'RichTextProxy',
    );
    return [for (final e in lines.evaluate()) tester.getRect(_byElement(e))];
  }

  for (final (lineHeight, scale) in [
    (40, 1.0),
    (40, 1.3),
    (27, 1.0),
    (90, 1.0),
  ])
    for (final MapEntry(key: name, value: text) in _texts.entries)
      testWidgets('$name fit, line height $lineHeight, scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = EditorPage.defaultSize;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final scaler = TextScaler.linear(scale);

        final pages = (await tester.runAsync(
          () => paginate(text, lineHeight: lineHeight, textScaler: scaler),
        ))!;
        expect(pages.length, greaterThan(1));

        // nothing is lost or repeated
        String letters(Iterable<McpLine> lines) =>
            lines.map((line) => line.text).join().replaceAll(RegExp(r'\s'), '');
        expect(
          letters(pages.expand((page) => page)),
          letters(McpMarkdown.parse(text).expand((section) => section)),
        );

        for (final (i, lines) in pages.indexed) {
          final page = createTypedPage(lines);
          final rects = await render(tester, page, lineHeight, scaler);
          expect(rects, hasLength(lines.length));
          for (var j = 1; j < rects.length; j++) {
            expect(
              rects[j].top,
              moreOrLessEquals(rects[j - 1].bottom, epsilon: 0.01),
              reason: 'line $j of page $i',
            );
          }
          expect(
            rects.last.bottom,
            lessThanOrEqualTo(EditorPage.defaultHeight - lineHeight * 1.49),
            reason: 'page $i',
          );
          if (name.contains('paragraph') && i < pages.length - 1) {
            expect(
              rects.last.bottom,
              greaterThan(EditorPage.defaultHeight - lineHeight * 4.5 * scale),
              reason: 'page $i should be full',
            );
          }
          await tester.pumpWidget(const SizedBox());
          page.dispose();
        }
      });

  test('a heading is not left alone at the end of a page', () async {
    for (var n = 25; n < 35; n++) {
      final pages = await paginate(
        '${'satır\n' * n}## Başlık\n### Alt\n- ${_sentence * 4}',
      );
      expect(pages.first.last.isHeading, isFalse, reason: '$n lines');
      expect(pages.first.last.isBlank, isFalse, reason: '$n lines');
    }
  });

  test('stops at the page limit', () async {
    await expectLater(
      paginate('a\n---\n' * 11, maxPages: 10),
      throwsA(isA<McpTooManyPages>()),
    );
    expect(await paginate('a\n---\n' * 10, maxPages: 10), hasLength(10));
  });
}

Finder _byElement(Element element) =>
    find.byElementPredicate((other) => identical(other, element));
