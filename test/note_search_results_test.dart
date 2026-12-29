import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/home_layout_button.dart';
import 'package:saber/components/home/note_search_results.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/search/note_text_search.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/editor/editor_tabs.dart';
import 'package:saber/pages/home/browse.dart';
import 'package:saber/pages/home/home.dart';

import 'utils/test_mock_channel_handlers.dart';

Map<String, dynamic> _page(String text) => {
  'w': 1000.0,
  'h': 1400.0,
  'tb': [
    {
      'id': 0,
      'x': 10.0,
      'y': 10.0,
      'w': 300.0,
      't': text,
      's': 24.0,
      'c': 0xff000000,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockWindowManager();
  FlavorConfig.setup();

  late Directory dir;
  late GoRouter router;

  setUpAll(() => LocaleSettings.instance.loadLocale(AppLocale.tr));

  setUp(() async {
    EditorState.forgetFinalSavesForTest();
    dir = await Directory.systemTemp.createTemp('note_search_results_test');
    await FileManager.init(
      documentsDirectory: '${dir.path}/notes',
      shouldWatchRootDirectory: false,
    );
    NoteIndex.notes.value = null;
    NoteTextSearch.instance = NoteTextSearch(
      directory: () async => '${dir.path}/index',
    );
    stows.sentryConsent.value = .granted;
    BrowsePage.overrideChildren = DirectoryChildren(const [], const []);
  });
  tearDown(() async {
    BrowsePage.overrideChildren = null;
    OpenNotes.instance.clearForTest();
    LocaleSettings.setLocaleSync(AppLocale.en);
    stows.homeLayout.value = stows.homeLayout.defaultValue;
  });

  void write(String path, List<String> pages) =>
      FileManager.getFile('$path.sbn2')
        ..createSync(recursive: true)
        ..writeAsBytesSync(
          BsonCodec.serialize({
            'v': 19,
            'z': [for (final page in pages) _page(page)],
          }).byteList,
        );

  /// Lets real file IO finish, which fake async can't do by itself.
  Future<void> settle(WidgetTester tester, {int times = 40}) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpHome(WidgetTester tester) async {
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              const HomePage(subpage: HomePage.browseSubpage, path: null),
        ),
        GoRoute(
          path: RoutePaths.edit,
          builder: (_, state) => EditorTabsHost(
            path: state.uri.queryParameters['path'],
            pageIndex: int.tryParse(state.uri.queryParameters['page'] ?? ''),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp.router(
          routerConfig: router,
          // The default one needs a shader
          theme: ThemeData(splashFactory: InkRipple.splashFactory),
        ),
      ),
    );
    await settle(tester, times: 10);
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
  }

  Future<void> type(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pump(NoteSearchResults.debounceDuration);
    await settle(tester);
  }

  Finder snippet(String text) => find.descendant(
    of: find.byType(NoteSearchResults),
    matching: find.textContaining(text, findRichText: true),
  );

  EditorState editor(WidgetTester tester) =>
      tester.state<EditorState>(find.byType(Editor));

  testWidgets('lists names first, then pages, three for each note', (
    tester,
  ) async {
    write('/Türev', ['boş']);
    write('/Ders/Konular', [
      'giriş',
      for (var i = 0; i < 5; i++) 'türev örneği $i',
    ]);
    await pumpHome(tester);
    await type(tester, 'türev');

    final name = tester.getTopLeft(find.text('Türev'));
    final heading = tester.getTopLeft(find.text(t.noteSearch.inNotes));
    final inside = tester.getTopLeft(find.text('Konular'));
    expect(name.dy, lessThan(heading.dy));
    expect(heading.dy, lessThan(inside.dy));
    expect(find.text('Ders'), findsOneWidget);
    expect(snippet('örneği'), findsNWidgets(3));
    expect(find.text(t.noteSearch.page(n: 2)), findsOneWidget);
    expect(find.text(t.noteSearch.page(n: 1)), findsNothing);

    final more = find.text(t.noteSearch.more(n: 2));
    await tester.ensureVisible(more);
    await tester.pump();
    await tester.tap(more);
    await tester.pump();
    expect(more, findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pump();
    expect(snippet('örneği 4'), findsOneWidget);
  });

  testWidgets('waits until typing stops, and drops the previous search', (
    tester,
  ) async {
    write('/a', ['kuantum']);
    write('/b', ['kuantil']);
    await pumpHome(tester);

    await tester.enterText(find.byType(TextField), 'kuantu');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextField), 'kuanti');
    await tester.pump(const Duration(milliseconds: 200));
    expect(Directory('${dir.path}/index').existsSync(), isFalse);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'kuantum');
    await tester.pump(NoteSearchResults.debounceDuration);
    await settle(tester);
    expect(snippet('kuantum'), findsOneWidget);
    expect(snippet('kuantil'), findsNothing);
  });

  testWidgets('a deleted note disappears from the results', (tester) async {
    write('/a', ['metin']);
    await pumpHome(tester);
    await type(tester, 'metin');
    expect(snippet('metin'), findsOneWidget);

    await tester.runAsync(() async {
      await FileManager.deleteFile('/a.sbn2');
      // NoteIndex itself only follows changes in the first test of a file
      NoteIndex.notes.value = await NoteIndex.scan();
    });
    await settle(tester);
    expect(snippet('metin'), findsNothing);
    expect(find.textContaining(t.noteSearch.nothingInside), findsOneWidget);
  });

  testWidgets('a result opens the note at its page', (tester) async {
    write('/a', [for (var i = 0; i < 5; i++) 'sayfa-$i']);
    await pumpHome(tester);
    await type(tester, 'sayfa-3');
    await tester.tap(snippet('sayfa-3'));
    await settle(tester);
    expect(editor(tester).currentPageIndex, 3);

    // it's now open in a tab, which has its own scroll position
    router.pop();
    await settle(tester);
    await tester.pumpAndSettle();
    expect(OpenNotes.instance.contains('/a'), isTrue);
    await type(tester, 'sayfa-0');
    await tester.tap(snippet('sayfa-0'));
    await settle(tester);
    expect(editor(tester).currentPageIndex, 0);
    expect(OpenNotes.instance.notes, hasLength(1));

    // and while the editor is shown
    router.push(RoutePaths.editFilePath('/a', pageIndex: 2));
    await settle(tester);
    expect(find.byType(Editor), findsOneWidget);
    expect(editor(tester).currentPageIndex, 2);
  });

  group('Results do not overflow', () {
    for (final size in const [Size(1280, 800), Size(800, 1280), Size(400, 800)])
      for (final layout in const [HomeLayout.shelf, HomeLayout.list])
        testWidgets('at $size as ${layout.name}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          stows.homeLayout.value = layout;
          LocaleSettings.setLocaleSync(AppLocale.tr);
          final long = 'uzun bir metin ' * 20;
          write('/${'klasör-' * 7}/${'not adı-' * 7}', [
            for (var i = 0; i < 5; i++) '$long aranan $long',
          ]);
          write('/aranan', ['aranan']);
          await pumpHome(tester);
          await type(tester, 'aranan');

          expect(tester.takeException(), isNull);
          expect(find.text('Not içinde'), findsOneWidget);
          expect(snippet('aranan'), findsWidgets);

          await type(tester, 'olmayan');
          expect(find.text(t.noteSearch.nothingInside), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
  });
}
