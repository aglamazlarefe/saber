import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/components/home/preview_card.dart';
import 'package:saber/components/home/shelf_cards.dart';
import 'package:saber/components/home/thumbnail_image.dart';
import 'package:saber/components/toolbar/editor_bottom_sheet.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/note_cover.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/text_box.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/editor/editor_tabs.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Each test uses its own note names, so files from earlier tests don't clash.
var _run = 0;

Stroke newStroke(EditorPage page, int pageIndex, [double x = 100]) =>
    Stroke(
        color: Colors.black,
        pressureEnabled: false,
        options: StrokeOptions(size: 10, isComplete: true),
        pageIndex: pageIndex,
        page: page,
        toolId: .fountainPen,
      )
      ..addPoint(Offset(x, 100))
      ..addPoint(Offset(x + 100, 150))
      ..addPoint(Offset(x + 200, 300));

/// The default ink effect needs a shader that isn't always built.
final theme = ThemeData(splashFactory: NoSplash.splashFactory);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String a;
  late String b;

  setUpAll(() {
    setupMockPathProvider();
    setupMockWindowManager();
    FlavorConfig.setup();
  });

  setUp(() async {
    EditorState.forgetFinalSavesForTest();
    _run++;
    a = '/cover-a-$_run';
    b = '/cover-b-$_run';
    await FileManager.init(shouldWatchRootDirectory: false);
  });

  tearDown(() => OpenNotes.instance.clearForTest());

  /// Lets real file IO finish, which fake async can't do by itself.
  Future<void> settle(WidgetTester tester, [int rounds = 25]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpApp(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(theme: theme, home: home),
      ),
    );
    await settle(tester);
  }

  EditorState editor(WidgetTester tester) => tester.state(find.byType(Editor));

  void addStroke(WidgetTester tester, int pageIndex) {
    final state = editor(tester);
    while (state.coreInfo.pages.length <= pageIndex) {
      state.createPage(state.coreInfo.pages.length - 1);
    }
    final page = state.coreInfo.pages[pageIndex];
    final stroke = newStroke(page, pageIndex);
    page.insertStroke(stroke);
    state.history.recordChange(HistoricAdd(strokes: [stroke], images: []));
    state.autosaveAfterDelay();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.runAsync(() => editor(tester).saveToFile());
    expect(editor(tester).savingState.value, SavingState.saved);
    await settle(tester, 10);
  }

  File noteFile(String path) => FileManager.getFile('$path${Editor.extension}');
  File coverFile(String path) => NoteCover.fileOf('$path${Editor.extension}');

  Future<int> strokesOnDisk(WidgetTester tester, String path) async {
    final info = await tester.runAsync(
      () => EditorCoreInfo.loadFromFilePath(path),
    );
    return info!.pages.expand((page) => page.strokes).length;
  }

  /// Leaves a note with one stroke and its cover on disk.
  Future<void> createNote(WidgetTester tester, String path) async {
    await pumpApp(tester, EditorTabsHost(path: path));
    addStroke(tester, 0);
    await save(tester);
    await pumpApp(tester, const SizedBox());
    OpenNotes.instance.clearForTest();
    expect(coverFile(path).existsSync(), isTrue);
    NoteCover.renderCount = 0;
  }

  testWidgets('changes which cannot be undone are saved when leaving', (
    tester,
  ) async {
    await createNote(tester, a);
    await pumpApp(tester, EditorTabsHost(path: a));
    final state = editor(tester);
    expect(state.history.isCurrentStateSaved, isTrue);

    final sheet = state.bottomSheet(state.context) as EditorBottomSheet;
    sheet.setLineHeight(77);
    expect(state.savingState.value, SavingState.waitingToSave);
    await save(tester);
    expect(state.history.isCurrentStateSaved, isTrue);

    sheet.setLineThickness(5);
    expect(state.history.isCurrentStateSaved, isFalse);
    await pumpApp(tester, const SizedBox());

    final info = await tester.runAsync(
      () => EditorCoreInfo.loadFromFilePath(a),
    );
    expect(info!.lineHeight, 77);
    expect(info.lineThickness, 5);
  });

  testWidgets('the first save makes a cover, further ones do not', (
    tester,
  ) async {
    NoteCover.renderCount = 0;
    await pumpApp(tester, EditorTabsHost(path: a));
    addStroke(tester, 0);
    await save(tester);
    expect(NoteCover.renderCount, 1);

    addStroke(tester, 0);
    await save(tester);
    expect(await strokesOnDisk(tester, a), 2);
    expect(NoteCover.renderCount, 1);
  });

  for (final pageIndex in [0, 1]) {
    testWidgets('10 autosaves on page ${pageIndex + 1}, then leaving', (
      tester,
    ) async {
      await createNote(tester, a);
      await pumpApp(tester, EditorTabsHost(path: a));
      for (var i = 0; i < 10; i++) {
        addStroke(tester, pageIndex);
        await save(tester);
        expect(await strokesOnDisk(tester, a), 2 + i);
      }
      final whileWriting = NoteCover.renderCount;
      await pumpApp(tester, const SizedBox());
      debugPrint(
        'Page ${pageIndex + 1}, 10 autosaves: $whileWriting covers rendered '
        'while writing, ${NoteCover.renderCount} after leaving (before: 10)',
      );

      expect(whileWriting, 0);
      expect(NoteCover.renderCount, pageIndex == 0 ? 1 : 0);
      // so that it isn't rendered again next time
      expect(NoteCover.isOutdated('$a${Editor.extension}'), isFalse);
    });
  }

  testWidgets('switching tabs updates the cover', (tester) async {
    await createNote(tester, a);
    await createNote(tester, b);
    OpenNotes.instance.open(b);
    await pumpApp(tester, EditorTabsHost(path: a));
    final before = coverFile(a).readAsBytesSync();
    addStroke(tester, 0);
    editor(tester).coreInfo.pages.first.strokes.last
        .shift(const Offset(300, 300));

    await tester.tap(
      find.descendant(
        of: find.byType(EditorTabStrip),
        matching: find.text(b.substring(1)),
      ),
    );
    await settle(tester);

    expect(editor(tester).coreInfo.filePath, b);
    expect(NoteCover.renderCount, 1);
    expect(coverFile(a).readAsBytesSync(), isNot(before));
    expect(await strokesOnDisk(tester, a), 2);
  });

  testWidgets('Back updates the cover, also after it was autosaved', (
    tester,
  ) async {
    await createNote(tester, a);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: theme,
          navigatorKey: navigatorKey,
          home: const Text('home'),
        ),
      ),
    );
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => EditorTabsHost(path: a)),
    );
    await settle(tester);
    addStroke(tester, 0);
    await save(tester);
    expect(NoteCover.renderCount, 0);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await settle(tester);
    await tester.pumpAndSettle();
    await settle(tester);

    expect(find.byType(Editor), findsNothing);
    expect(NoteCover.renderCount, 1);
    expect(NoteCover.isOutdated('$a${Editor.extension}'), isFalse);
  });

  testWidgets('going to the background updates the cover once', (tester) async {
    await createNote(tester, a);
    await pumpApp(tester, EditorTabsHost(path: a));
    addStroke(tester, 0);
    await save(tester);
    addStroke(tester, 0);

    tester.binding.handleAppLifecycleStateChanged(.inactive);
    tester.binding.handleAppLifecycleStateChanged(.hidden);
    await settle(tester);
    expect(NoteCover.renderCount, 1);
    expect(await strokesOnDisk(tester, a), 3);

    tester.binding.handleAppLifecycleStateChanged(.inactive);
    tester.binding.handleAppLifecycleStateChanged(.resumed);
    await settle(tester);
    await pumpApp(tester, const SizedBox());
    expect(NoteCover.renderCount, 1);
  });

  for (final missing in [true, false]) {
    testWidgets('${missing ? 'a missing' : 'an older'} cover is refreshed by '
        'opening and leaving the note', (tester) async {
      await createNote(tester, a);
      if (missing) {
        coverFile(a).deleteSync();
      } else {
        coverFile(a).setLastModifiedSync(DateTime(2020));
      }
      final note = noteFile(a).readAsBytesSync();

      await pumpApp(tester, EditorTabsHost(path: a));
      expect(NoteCover.renderCount, 0);
      await pumpApp(tester, const SizedBox());

      expect(NoteCover.renderCount, 1);
      expect(NoteCover.isOutdated('$a${Editor.extension}'), isFalse);
      expect(noteFile(a).readAsBytesSync(), note);
    });
  }

  testWidgets('a cover that cannot be written does not affect the note', (
    tester,
  ) async {
    await createNote(tester, a);
    coverFile(a).deleteSync();
    Directory(coverFile(a).path).createSync();
    addTearDown(() => Directory(coverFile(a).path).deleteSync());

    await pumpApp(tester, EditorTabsHost(path: a));
    addStroke(tester, 0);
    await save(tester);
    await pumpApp(tester, const SizedBox());

    expect(await strokesOnDisk(tester, a), 2);
  });

  testWidgets('a deleted note gets no new cover', (tester) async {
    await createNote(tester, a);
    await pumpApp(tester, EditorTabsHost(path: a));
    addStroke(tester, 0);
    await save(tester);
    noteFile(a).deleteSync();
    coverFile(a).deleteSync();
    await pumpApp(tester, const SizedBox());

    expect(coverFile(a).existsSync(), isFalse);
  });

  group('NoteCover.signature', () {
    late EditorCoreInfo info;
    setUp(() {
      info = EditorCoreInfo(filePath: '/x')
        ..pages = [EditorPage(), EditorPage()];
      info.pages[0].strokes.add(newStroke(info.pages[0], 0));
    });

    final changes = <String, void Function()>{
      'a stroke is added': () =>
          info.pages[0].strokes.add(newStroke(info.pages[0], 0)),
      'a stroke is erased': () => info.pages[0].strokes.clear(),
      'a stroke is moved': () =>
          info.pages[0].strokes.first.shift(const Offset(0, 1)),
      'a stroke is recolored': () =>
          info.pages[0].strokes.first.color = Colors.red,
      'text is typed': () =>
          info.pages[0].quill.controller.document.insert(0, 'a'),
      'a text box is added': () => info.pages[0].setTextBox(
        0,
        const TextBox(
          id: 0,
          position: .zero,
          width: 200,
          text: 'a',
          fontSize: 20,
        ),
      ),
      'the line height changes': () => info.lineHeight++,
      'the pattern changes': () => info.backgroundPattern =
          info.backgroundPattern == .grid ? .lined : .grid,
      'pages are reordered': () => info.pages = info.pages.reversed.toList(),
    };
    for (final MapEntry(key: name, value: change) in changes.entries) {
      test('changes when $name', () {
        final before = NoteCover.signature(info);
        expect(NoteCover.signature(info), before);
        change();
        expect(NoteCover.signature(info), isNot(before));
      });
    }

    test('ignores other pages, and is restored by undo', () {
      final before = NoteCover.signature(info);
      info.pages[1].strokes.add(newStroke(info.pages[1], 1));
      expect(NoteCover.signature(info), before);

      final stroke = info.pages[0].strokes.removeLast();
      info.pages[0].strokes.add(stroke);
      expect(NoteCover.signature(info), before);
    });

    test('is cheap for thousands of strokes', () {
      final page = info.pages[0];
      for (var i = 0; i < 5000; i++) {
        page.strokes.add(newStroke(page, 0, i / 10));
      }
      NoteCover.signature(info);
      final stopwatch = Stopwatch()..start();
      for (var i = 0; i < 20; i++) NoteCover.signature(info);
      debugPrint(
        'Signature of 5000 strokes: ${stopwatch.elapsedMicroseconds / 20} µs',
      );
      expect(stopwatch.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('Decoding covers', () {
    late Uint8List png;
    setUpAll(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.red, .src);
      final image = await recorder.endRecording().toImage(720, 1008);
      png = (await image.toByteData(format: .png))!.buffer.asUint8List();
      image.dispose();
    });

    ui.Image decoded(WidgetTester tester) => tester
        .widget<RawImage>(
          find.descendant(
            of: find.byType(ThumbnailImage),
            matching: find.byType(RawImage),
          ),
        )
        .image!;

    testWidgets('uses the display size', (tester) async {
      addTearDown(tester.view.reset);
      final image = MemoryImage(png);
      for (final (width, dpr, expected) in [
        (170.0, 2.0, 360),
        (170.0, 2.5, 540),
        (48.0, 2.0, 360),
        (600.0, 2.0, 720), // never upscaled
      ]) {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = const Size(1000, 1000) * dpr;
        await pumpApp(
          tester,
          Center(
            child: SizedBox(
              width: width,
              height: width * 1.4,
              child: ThumbnailImage(
                image: image,
                invert: false,
                fit: .fitWidth,
              ),
            ),
          ),
        );
        final result = decoded(tester);
        expect(result.width, expected);
        debugPrint(
          'Cover shown at $width x $dpr: ${result.width}x${result.height}, '
          '${result.width * result.height * 4 ~/ 1024} KiB '
          '(before: ${720 * 1008 * 4 ~/ 1024} KiB)',
        );
      }
    });

    testWidgets('evict forgets every size', (tester) async {
      final file = File('${Directory.systemTemp.path}/evict-$_run.png')
        ..writeAsBytesSync(png);
      addTearDown(file.deleteSync);
      final image = FileImage(file);
      final sizes = [
        for (final width in [100.0, 500.0, 720.0])
          ThumbnailImage.resized(image, width),
      ];
      final context = await () async {
        await pumpApp(tester, const SizedBox());
        return tester.element(find.byType(SizedBox).first);
      }();
      Future<List<bool>> cached() async => [
        for (final size in sizes)
          (await size.obtainCacheStatus(configuration: .empty))!.tracked,
      ];
      await tester.runAsync(() async {
        for (final size in sizes) await precacheImage(size, context);
        expect(await cached(), [true, true, true]);
        ThumbnailImage.evict(image);
        await null;
        expect(await cached(), [false, false, false]);
      });
    });
  });

  testWidgets('home cards show a cover that is written after the note', (
    tester,
  ) async {
    await createNote(tester, a);
    final png = coverFile(a).readAsBytesSync();
    coverFile(a).deleteSync();
    await pumpApp(
      tester,
      Scaffold(
        body: SizedBox(
          width: 170,
          height: 238,
          child: PreviewCard(
            filePath: a,
            toggleSelection: (_, _) {},
            selected: false,
            isAnythingSelected: false,
            layout: (_, thumbnail) => thumbnail,
          ),
        ),
      ),
    );
    expect(find.byType(ThumbnailImage), findsNothing);

    await tester.runAsync(
      () => FileManager.writeFile(
        '$a${Editor.extension}.p',
        png,
        awaitWrite: true,
      ),
    );
    await settle(tester);
    expect(find.byType(ThumbnailImage), findsOneWidget);
  });

  testWidgets('a folder reads its covers again only when one changed', (
    tester,
  ) async {
    await createNote(tester, a);
    Widget folder(int revision) => SizedBox(
      width: 170,
      height: 238,
      child: FolderCover(notePaths: [a], previewRevision: revision),
    );
    await pumpApp(tester, folder(0));
    expect(find.byType(ThumbnailImage), findsOneWidget);

    coverFile(a).deleteSync();
    await pumpApp(tester, folder(0));
    expect(find.byType(ThumbnailImage), findsOneWidget);
    await pumpApp(tester, folder(1));
    expect(find.byType(ThumbnailImage), findsNothing);
  });
}
