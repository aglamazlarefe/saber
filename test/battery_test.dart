import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/canvas.dart';
import 'package:saber/components/canvas/canvas_gesture_detector.dart';
import 'package:saber/components/home/notes_view.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/laser_pointer.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/editor/editor_tabs.dart';
import 'package:saber/pages/home/home.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Guards against work (frames, rebuilds, file scans) that nobody can see.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockWindowManager();
  FlavorConfig.setup();

  late Directory dir;

  setUp(() async {
    EditorState.forgetFinalSavesForTest();
    dir = await Directory.systemTemp.createTemp('saber_battery_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    stows.sentryConsent.value = .granted;
    stows.shouldCheckForUpdates.value = false;
    stows.recentFiles.value = [];
  });

  tearDown(() {
    OpenNotes.instance.clearForTest();
    CanvasTransformCache.clear();
  });

  /// Lets real file IO finish, which fake async can't do by itself.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  Future<void> writeNote(String path, {int assets = 0}) async {
    await FileManager.writeFile('$path.sbn2', [1], awaitWrite: true);
    for (var i = 0; i < assets; i++) {
      await FileManager.writeFile('$path.sbn2.$i', [1], awaitWrite: true);
    }
  }

  Future<GoRouter> pumpHome(WidgetTester tester, String subpage) async {
    final router = GoRouter(
      initialLocation: '${RoutePaths.prefixOfHome}/$subpage',
      routes: [
        GoRoute(
          path: RoutePaths.home,
          builder: (context, state) => HomePage(
            subpage: state.pathParameters['subpage']!,
            path: state.uri.queryParameters['path'],
          ),
        ),
        GoRoute(
          path: RoutePaths.edit,
          builder: (context, state) => const Scaffold(body: Text('editor')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(child: MaterialApp.router(routerConfig: router)),
    );
    await settle(tester);
    return router;
  }

  Future<EditorState> pumpEditor(WidgetTester tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: const MaterialApp(home: EditorTabsHost(path: '/battery')),
      ),
    );
    await settle(tester);
    return tester.state<EditorState>(find.byType(Editor));
  }

  /// Counts the widgets rebuilt during [action], by type.
  Future<Map<Type, int>> rebuildsDuring(Future<void> Function() action) async {
    final counts = <Type, int>{};
    debugOnRebuildDirtyWidget = (element, _) => counts.update(
      element.widget.runtimeType,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
    try {
      await action();
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    return counts;
  }

  /// Counts the frames that the app asks for in [duration] by itself.
  Future<int> idleFrames(
    WidgetTester tester, [
    Duration duration = const Duration(seconds: 20),
  ]) async {
    var frames = 0;
    const step = Duration(milliseconds: 100);
    for (var time = Duration.zero; time < duration; time += step) {
      if (SchedulerBinding.instance.hasScheduledFrame) frames++;
      await tester.pump(step);
    }
    return frames;
  }

  for (final page in [
    HomePage.recentSubpage,
    HomePage.browseSubpage,
    HomePage.favouritesSubpage,
  ])
    testWidgets('$page: no frames while idle', (tester) async {
      await tester.runAsync(() => writeNote('/a'));
      await pumpHome(tester, page);
      await tester.pump(const Duration(seconds: 6));
      expect(await idleFrames(tester), 0);
    });

  testWidgets('editor: no frames while idle', (tester) async {
    stows.autosaveDelay.value = -1;
    addTearDown(
      () => stows.autosaveDelay.value = stows.autosaveDelay.defaultValue,
    );
    await pumpEditor(tester);
    expect(await idleFrames(tester), 0);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Editor)),
      kind: .stylus,
    );
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await gesture.up();
    // button animations and the zoom controls
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(await idleFrames(tester), 0);
  });

  for (final page in [
    HomePage.recentSubpage,
    HomePage.browseSubpage,
    HomePage.favouritesSubpage,
  ])
    testWidgets('$page: saving a note rebuilds it only once visible', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await writeNote('/a');
        await writeNote('/b');
      });
      stows.favouriteNotes.value = ['/a', '/b'];
      addTearDown(() => stows.favouriteNotes.value = []);
      final router = await pumpHome(tester, page);
      expect(find.text('b'), findsOneWidget);

      unawaited(router.push(RoutePaths.edit));
      await settle(tester);
      final hidden = await rebuildsDuring(() async {
        await tester.runAsync(() => writeNote('/b', assets: 10));
        await tester.runAsync(() => FileManager.deleteFile('/a.sbn2'));
        await settle(tester);
      });
      expect(hidden[NotesView], isNull);
      expect(hidden[ListTile], isNull); // the side menu

      router.pop();
      await settle(tester);
      expect(find.text('a'), findsNothing);
      expect(find.text('b'), findsOneWidget);
    });

  testWidgets('scrolling only builds pages that appear or disappear', (
    tester,
  ) async {
    final editor = await pumpEditor(tester);
    final pages = editor.coreInfo.pages;
    while (pages.length < 40) pages.add(EditorPage(size: pages.first.size));
    (editor.context as Element).markNeedsBuild();
    await settle(tester);

    int canvases(Map<Type, int> rebuilds) => rebuilds[Canvas] ?? 0;
    List<Canvas> shown() => [
      for (final canvas in tester.widgetList<Canvas>(find.byType(Canvas)))
        if (!canvas.placeholder) canvas,
    ];

    final small = await rebuildsDuring(() async {
      for (var i = 0; i < 20; i++) {
        scroll(editor, -1);
        await tester.pump(const Duration(milliseconds: 8));
      }
    });
    expect(small, isNotEmpty, reason: 'it did scroll');
    expect(canvases(small), lessThanOrEqualTo(2));

    final far = await rebuildsDuring(() async {
      for (var i = 0; i < 20; i++) {
        scroll(editor, -300);
        await tester.pump(const Duration(milliseconds: 8));
      }
    });
    expect(canvases(far), inInclusiveRange(2, 60));
    expect(shown().map((canvas) => canvas.pageIndex), isNot(contains(0)));
    expect(shown(), isNotEmpty);

    // Changes still show up
    editor.currentTool = Eraser();
    (editor.context as Element).markNeedsBuild();
    await tester.pump();
    expect(
      shown().map((canvas) => canvas.currentTool),
      everyElement(isA<Eraser>()),
    );
    await settle(tester);
  });

  testWidgets('pen moves neither rebuild widgets nor repaint the page', (
    tester,
  ) async {
    final editor = await pumpEditor(tester);
    for (final tool in <Tool>[
      editor.currentTool,
      LaserPointer.currentLaserPointer,
      Select.currentSelect,
      Eraser(),
    ]) {
      editor.currentTool = tool;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(Editor)) + Offset(-100, _toolY(tool)),
        kind: .stylus,
      );
      await gesture.moveBy(const Offset(10, 0));
      // button animations
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      var pageRepaints = 0, liveRepaints = 0;
      void onPage() => pageRepaints++;
      void onLive() => liveRepaints++;
      final page = editor.coreInfo.pages.first..addListener(onPage);
      page.liveStrokeListenable.addListener(onLive);
      final rebuilds = await rebuildsDuring(() async {
        for (var i = 0; i < 20; i++) {
          await gesture.moveBy(const Offset(5, 0));
          await tester.pump(const Duration(milliseconds: 8));
        }
      });
      page.removeListener(onPage);
      page.liveStrokeListenable.removeListener(onLive);

      expect(rebuilds, isEmpty, reason: '${tool.toolId}');
      expect(pageRepaints, 0, reason: '${tool.toolId}');
      expect(liveRepaints, tool is Eraser ? 0 : 20, reason: '${tool.toolId}');
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
    }
    await settle(tester);
  });

  testWidgets('erasing a stroke repaints the page', (tester) async {
    final editor = await pumpEditor(tester);
    final center = tester.getCenter(find.byType(Editor));
    final strokes = editor.coreInfo.pages.first.strokes;
    for (final tool in [editor.currentTool, Eraser()]) {
      editor.currentTool = tool;
      var pageRepaints = 0;
      void onPage() => pageRepaints++;
      final page = editor.coreInfo.pages.first..addListener(onPage);
      final gesture = await tester.startGesture(
        center - (tool is Eraser ? const Offset(0, 100) : .zero),
        kind: .stylus,
      );
      final before = pageRepaints;
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(
          tool is Eraser ? const Offset(0, 10) : const Offset(1, 0),
        );
        await tester.pump(const Duration(milliseconds: 8));
      }
      await gesture.up();
      await tester.pump();
      page.removeListener(onPage);
      if (tool is Eraser) {
        expect(pageRepaints, greaterThan(before));
        expect(editor.history.canUndo, isTrue);
      } else {
        expect(strokes, hasLength(1));
      }
    }
    await settle(tester);
  });
}

void scroll(EditorState editor, double dy) {
  final controller = editor.transformationControllerForTest;
  controller.value = controller.value.clone()
    ..leftTranslateByDouble(0, dy, 0, 1);
}

/// Apart from each other, so that the eraser is over empty paper.
double _toolY(Tool tool) => tool is Eraser ? 120 : 0;
