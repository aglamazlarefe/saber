import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/canvas.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/editor/editor_tabs.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Images must still be the right ones after a note was changed, saved, and
/// opened again, since each is only a numbered file next to the note.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const path = '/note-assets';
  final png = File('assets/icon/icon.png').readAsBytesSync();

  /// A valid image that can be told apart by its last byte.
  Uint8List photo(int id) => Uint8List.fromList([...png, id]);

  setUpAll(() async {
    setupMockPathProvider();
    setupMockWindowManager();
    FlavorConfig.setup();
    await FileManager.init(shouldWatchRootDirectory: false);
  });
  setUp(EditorState.forgetFinalSavesForTest);
  tearDown(OpenNotes.instance.clearForTest);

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
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  Future<EditorState> open(WidgetTester tester) async {
    await pumpApp(tester, const SizedBox());
    OpenNotes.instance.clearForTest();
    await pumpApp(tester, const EditorTabsHost(path: path));
    return tester.state(find.byType(Editor));
  }

  EditorImage newImage(EditorState state, int id) => PngEditorImage(
    id: state.coreInfo.nextImageId++,
    assetCache: state.coreInfo.assetCache,
    extension: '.png',
    imageProvider: MemoryImage(photo(id)),
    pageIndex: 0,
    pageSize: null,
    dstRect: Rect.fromLTWH(10.0 + 60 * id, 10, 50, 50),
    srcRect: const .fromLTWH(0, 0, 50, 50),
    onMoveImage: null,
    onDeleteImage: null,
    onMiscChange: null,
  );

  Future<void> save(WidgetTester tester, EditorState state) async {
    state.autosaveAfterDelay();
    await tester.runAsync(state.saveToFile);
    expect(state.history.isCurrentStateSaved, isTrue);
  }

  /// The ids of the photos on the first page, according to the disk.
  Future<List<int>?> onDisk(WidgetTester tester) => tester.runAsync(() async {
    final note = await EditorCoreInfo.loadFromFilePath(path);
    return [
      for (final image in note.pages.first.images)
        switch ((image as PngEditorImage).imageProvider) {
          FileImage(:final file) => file.readAsBytesSync().last,
          final other => throw StateError('$other'),
        },
    ];
  });

  testWidgets('images stay the right ones', (tester) async {
    var state = await open(tester);
    var images = state.coreInfo.pages.first.images;
    for (final id in [1, 2, 3]) {
      final image = newImage(state, id);
      images.add(image);
      state.history.recordChange(HistoricAdd(strokes: [], images: [image]));
    }
    await save(tester, state);
    expect(await onDisk(tester), [1, 2, 3]);

    state = await open(tester);
    images = state.coreInfo.pages.first.images;
    expect(images, hasLength(3));
    final inserted = newImage(state, 4);
    images.insert(0, inserted);
    for (var i = 0; i < 3; i++) {
      state.history.recordChange(HistoricAdd(strokes: [], images: [inserted]));
      await save(tester, state);
      expect(await onDisk(tester), [4, 1, 2, 3], reason: 'save $i');
    }

    final deleted = images[1];
    state.onDeleteImage(deleted);
    await save(tester, state);
    expect(await onDisk(tester), [4, 2, 3]);
    state.undo();
    await save(tester, state);
    expect(await onDisk(tester), unorderedEquals([1, 2, 3, 4]));

    state.onDeleteImage(deleted);
    await save(tester, state);
    state = await open(tester);
    images = state.coreInfo.pages.first.images;
    final last = newImage(state, 5);
    images.add(last);
    state.history.recordChange(HistoricAdd(strokes: [], images: [last]));
    await save(tester, state);
    expect(await onDisk(tester), unorderedEquals([2, 3, 4, 5]));
    await pumpApp(tester, const SizedBox());
    // Images are only unloaded a few seconds after they were shown
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a background keeps its photo when it is deleted and restored', (
    tester,
  ) async {
    Future<int?> backgroundOnDisk() => tester
        .runAsync(() async {
          final note = await EditorCoreInfo.loadFromFilePath(path);
          final image = note.pages.first.backgroundImage as PngEditorImage?;
          if (image == null) return -1;
          return (image.imageProvider as FileImage).file.readAsBytesSync().last;
        })
        .then((id) => id == -1 ? null : id);

    final state = await open(tester);
    final page = state.coreInfo.pages.first;
    final image = newImage(state, 6);
    page.images.insert(0, image);
    state.history.recordChange(HistoricAdd(strokes: [], images: [image]));
    final dynamic wrapper = state.pageBuilder(state.context, 0);
    (wrapper.child as Canvas).setAsBackground!(image);
    await save(tester, state);
    expect(await backgroundOnDisk(), 6);

    state.onDeleteImage(image);
    // must not take the place of the deleted photo
    final other = newImage(state, 7);
    page.images.add(other);
    state.history.recordChange(HistoricAdd(strokes: [], images: [other]));
    await save(tester, state);
    expect(await backgroundOnDisk(), isNull);

    state
      ..undo()
      ..undo();
    await save(tester, state);
    expect(await backgroundOnDisk(), 6);
    state.undo();
    await save(tester, state);
    expect(await backgroundOnDisk(), isNull);
    expect(await onDisk(tester), contains(6));
    await pumpApp(tester, const SizedBox());
    // Images are only unloaded a few seconds after they were shown
    await tester.pump(const Duration(seconds: 10));
  });
}
