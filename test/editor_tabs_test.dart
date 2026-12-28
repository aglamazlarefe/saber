import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/save_indicator.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/editor/editor_tabs.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Each test uses its own note names, so files from earlier tests don't clash.
var _run = 0;

String title(String path) => path.substring(1);

/// The tab of [path]; its name is also in the title field above the tabs.
Finder tabOf(String path) => find.descendant(
  of: find.byType(EditorTabStrip),
  matching: find.text(title(path)),
);

void main() {
  late String a;
  late String b;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupMockPathProvider();
    setupMockWindowManager();
    FlavorConfig.setup();
  });

  setUp(() async {
    EditorState.forgetFinalSavesForTest();
    _run++;
    a = '/tabs-a-$_run';
    b = '/tabs-b-$_run';
    await FileManager.init();
  });

  tearDown(() => OpenNotes.instance.clearForTest());

  /// Lets real file IO finish, which fake async can't do by itself.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpApp(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      TranslationProvider(child: MaterialApp(home: home)),
    );
    await settle(tester);
  }

  Future<void> pumpHost(WidgetTester tester, String? path) =>
      pumpApp(tester, EditorTabsHost(path: path));

  EditorState editorState(WidgetTester tester) =>
      tester.state<EditorState>(find.byType(Editor));

  /// Draws one stroke with the stylus, like the eraser tests do.
  Future<void> drawStroke(WidgetTester tester) async {
    final center = tester.getCenter(find.byType(Editor));
    const left = Offset(-80, 0);
    final gesture = await tester.startGesture(center + left, kind: .stylus);
    for (var i = 1; i <= 4; ++i) {
      await gesture.moveTo(center + left + Offset(40.0 * i, 0));
      await tester.pump(const Duration(milliseconds: 10));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 20));
  }

  /// Puts a note with one stroke on disk, then removes its editor.
  Future<void> createNote(WidgetTester tester, String path) async {
    await pumpHost(tester, path);
    await drawStroke(tester);
    await tester.runAsync(() => editorState(tester).saveToFile());
    await pumpApp(tester, const SizedBox());
    OpenNotes.instance.clearForTest();
  }

  int strokesInMemory(WidgetTester tester) =>
      editorState(tester).coreInfo.pages.first.strokes.length;

  Future<int> strokesOnDisk(WidgetTester tester, String path) async {
    final info = await tester.runAsync(
      () => EditorCoreInfo.loadFromFilePath(path),
    );
    return info!.pages.first.strokes.length;
  }

  bool onDisk(String path) => EditorState.noteFileExists(path);

  Future<void> tapTab(WidgetTester tester, String path) async {
    await tester.tap(tabOf(path));
    await settle(tester);
  }

  testWidgets('draw, switch at once and come back: the stroke is saved', (
    tester,
  ) async {
    await createNote(tester, a);
    await createNote(tester, b);
    OpenNotes.instance.open(b);
    await pumpHost(tester, a);
    expect(strokesInMemory(tester), 1);

    await drawStroke(tester);
    await tapTab(tester, b);
    await tapTab(tester, a);

    expect(strokesInMemory(tester), 2);
    expect(await strokesOnDisk(tester, a), 2);
  });

  testWidgets('a closing editor keeps its own path and scroll position', (
    tester,
  ) async {
    await createNote(tester, a);
    await createNote(tester, b);
    final tabB = OpenNotes.instance.open(b);
    await pumpHost(tester, a);
    final editorA = editorState(tester);
    final tabA = OpenNotes.instance.active!;

    await tapTab(tester, b);

    expect(editorA.mounted, isFalse);
    expect(editorA.coreInfo.filePath, a);
    expect(tabA.viewport, isNotNull);
    expect(tabB.viewport, isNull);
  });

  testWidgets('A, B, A, B requested quickly ends on B with each own strokes', (
    tester,
  ) async {
    await createNote(tester, a);
    await createNote(tester, b);
    OpenNotes.instance.open(b);
    await pumpHost(tester, a);
    await drawStroke(tester);

    // no settling between the taps
    await tester.tap(tabOf(b));
    await tester.tap(tabOf(a));
    await tester.tap(tabOf(b));
    await settle(tester);

    expect(OpenNotes.instance.activePath, b);
    expect(editorState(tester).coreInfo.filePath, b);
    expect(await strokesOnDisk(tester, a), 2);
    expect(await strokesOnDisk(tester, b), 1);
  });

  testWidgets('the same note opened twice gives one tab', (tester) async {
    await createNote(tester, a);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: const Text('home'),
        ),
      ),
    );
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => EditorTabsHost(path: a)),
    );
    await settle(tester);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => EditorTabsHost(path: a)),
    );
    await settle(tester);

    expect(OpenNotes.instance.notes, hasLength(1));
    expect(find.byTooltip(t.editor.tabs.closeTab), findsOneWidget);
  });

  testWidgets('a failed save keeps the note open with its stroke', (
    tester,
  ) async {
    await createNote(tester, a);
    await createNote(tester, b);
    OpenNotes.instance.open(b);
    await pumpHost(tester, a);
    await drawStroke(tester);

    // a directory where the note file should be makes the save fail
    final file = FileManager.getFile('$a${Editor.extension}');
    await tester.runAsync(() async {
      await file.delete();
      await Directory(file.path).create();
    });
    addTearDown(() => Directory(file.path).deleteSync(recursive: true));

    await tapTab(tester, b);

    expect(OpenNotes.instance.activePath, a);
    expect(editorState(tester).coreInfo.filePath, a);
    expect(strokesInMemory(tester), 2);
    expect(find.text(t.editor.tabs.saveFailed), findsOneWidget);
  });

  testWidgets('a new note in a folder opens instead of reporting it missing', (
    tester,
  ) async {
    final path = '/folder-$_run/new-note';
    await pumpHost(tester, path);

    expect(OpenNotes.instance.activePath, path);
    expect(find.text(t.editor.tabs.noteNotFound), findsNothing);
    expect(find.byType(Editor), findsOneWidget);
  });

  testWidgets('renaming in the editor moves the tab and the file', (
    tester,
  ) async {
    await createNote(tester, a);
    await pumpHost(tester, a);

    final newPath = '/renamed-$_run';
    editorState(tester).filenameTextEditingController.text = title(newPath);
    await tester.runAsync(() => editorState(tester).flushForSwitch());
    await settle(tester);

    expect(OpenNotes.instance.activePath, newPath);
    expect(tabOf(newPath), findsOneWidget);
    expect(onDisk(a), isFalse);
    expect(onDisk(newPath), isTrue);
  });

  testWidgets('moving a note from elsewhere moves its tab', (tester) async {
    await createNote(tester, a);
    await pumpHost(tester, a);

    final movedPath = '/moved-$_run';
    await tester.runAsync(
      () => FileManager.moveFile(
        '$a${Editor.extension}',
        '$movedPath${Editor.extension}',
      ),
    );
    await settle(tester);

    expect(OpenNotes.instance.activePath, movedPath);
    expect(tabOf(movedPath), findsOneWidget);

    // leaving must not write the old path again
    await tapTab(tester, movedPath);
    expect(onDisk(a), isFalse);
    expect(onDisk(movedPath), isTrue);
  });

  testWidgets('a deleted note without changes closes and is not recreated', (
    tester,
  ) async {
    await createNote(tester, a);
    await createNote(tester, b);
    OpenNotes.instance.open(b);
    await pumpHost(tester, a);

    await tester.runAsync(
      () => FileManager.getFile('$a${Editor.extension}').delete(),
    );
    await tapTab(tester, b);

    expect(OpenNotes.instance.contains(a), isFalse);
    expect(OpenNotes.instance.activePath, b);
    expect(onDisk(a), isFalse);
  });

  testWidgets('a deleted note with an unsaved stroke is written again', (
    tester,
  ) async {
    await createNote(tester, a);
    await createNote(tester, b);
    OpenNotes.instance.open(b);
    await pumpHost(tester, a);
    await drawStroke(tester);

    await tester.runAsync(
      () => FileManager.getFile('$a${Editor.extension}').delete(),
    );
    await tapTab(tester, b);

    expect(OpenNotes.instance.contains(a), isTrue);
    expect(onDisk(a), isTrue);
    expect(await strokesOnDisk(tester, a), 2);
  });

  testWidgets('closing the last tab goes home', (tester) async {
    await createNote(tester, a);
    final router = GoRouter(
      initialLocation: '/edit',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home-page')),
        GoRoute(
          path: '/edit',
          builder: (_, _) => EditorTabsHost(path: a),
        ),
      ],
    );
    await tester.pumpWidget(
      TranslationProvider(child: MaterialApp.router(routerConfig: router)),
    );
    await settle(tester);

    // the strip must not take the place of the page
    expect(tester.getSize(find.byType(EditorTabStrip)).height, 40);
    await tester.tap(find.byTooltip(t.editor.tabs.closeTab));
    await settle(tester);

    expect(find.text('home-page'), findsOneWidget);
    expect(OpenNotes.instance.isEmpty, isTrue);
  });

  testWidgets('closing an inactive tab keeps the active one', (tester) async {
    await createNote(tester, a);
    await createNote(tester, b);
    await pumpHost(tester, a);
    OpenNotes.instance.open(b);
    await settle(tester);

    // the second close button belongs to the second tab (B)
    await tester.tap(find.byTooltip(t.editor.tabs.closeTab).last);
    await settle(tester);

    expect(OpenNotes.instance.contains(b), isFalse);
    expect(OpenNotes.instance.activePath, a);
    expect(editorState(tester).coreInfo.filePath, a);
  });

  for (final systemBack in [false, true]) {
    testWidgets('one press of Back saves and leaves '
        '(system button: $systemBack)', (tester) async {
      await createNote(tester, a);
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            navigatorKey: navigatorKey,
            home: const Text('home'),
          ),
        ),
      );
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => EditorTabsHost(path: a)),
      );
      await settle(tester);
      await drawStroke(tester);
      expect(editorState(tester).savingState.value, SavingState.waitingToSave);

      if (systemBack) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byIcon(Icons.arrow_back));
      }
      await settle(tester);
      await tester.pumpAndSettle(); // the page transition

      expect(find.byType(Editor), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(await strokesOnDisk(tester, a), 2);
    });
  }

  testWidgets('going to the background saves the note', (tester) async {
    await createNote(tester, a);
    await pumpHost(tester, a);
    await drawStroke(tester);

    tester.binding.handleAppLifecycleStateChanged(.inactive);
    await settle(tester);
    tester.binding.handleAppLifecycleStateChanged(.resumed);
    await settle(tester);

    expect(editorState(tester).savingState.value, SavingState.saved);
    expect(await strokesOnDisk(tester, a), 2);
  });

  testWidgets('the whiteboard shows no tab strip', (tester) async {
    await pumpApp(tester, Editor(path: '/whiteboard-$_run'));

    expect(find.byType(EditorTabStrip), findsNothing);
    expect(find.byType(Editor), findsOneWidget);
  });

  testWidgets('opening another note right after Back opens it', (tester) async {
    await createNote(tester, a);
    await createNote(tester, b);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: const Text('home'),
        ),
      ),
    );
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => EditorTabsHost(path: a)),
    );
    await settle(tester);

    // Back, then open another note while the old route is still animating
    navigatorKey.currentState!.pop();
    await tester.pump(const Duration(milliseconds: 20));
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => EditorTabsHost(path: b)),
    );
    await settle(tester);

    expect(OpenNotes.instance.activePath, b);
    expect(editorState(tester).coreInfo.filePath, b);
  });
}
