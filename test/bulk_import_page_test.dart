import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/import/bulk_import_page.dart';
import 'package:saber/pages/import/merge_notes_dialog.dart';

import 'utils/test_mock_channel_handlers.dart';

const _longName =
    'a very long file name that certainly needs more than two lines on a phone '
    'because it goes on and on and on.pdf';

ImportFile file(String name, [List<String> folder = const []]) =>
    ImportFile(name: name, location: '/picked/$name', folder: folder);

final _picked = PickedFiles(
  folderName: 'Homework',
  isTruncated: true,
  files: [
    file('Reading Unit 10 Set 2.pdf'),
    file('Listening Unit 10 Set 2.pdf'),
    file(_longName, const ['English', 'a folder with quite a long name too']),
    file('My note.sbn2'),
    file('song.mp3'),
    file('../evil.pdf'),
  ],
);

/// Other tests running at the same time shouldn't share the temporary folder.
void _setTempFolder(String path) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => path,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('saber_bulk_import_page');
    _setTempFolder(p.join(dir.path, 'temp'));
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
  });
  tearDown(() => dir.delete(recursive: true));

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpPage(WidgetTester tester, PickedFiles files) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: BulkImportPage(
            files: Future.value(files),
            targetFolder: '/School',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder addButton(int n) =>
      find.widgetWithText(FilledButton, t.bulkImport.add(n: n));

  for (final size in const [Size(1280, 800), Size(400, 800)]) {
    testWidgets('The review page works at $size', (tester) async {
      setSize(tester, size);
      await pumpPage(tester, _picked);
      expect(tester.takeException(), isNull);
      expect(
        find.text(t.bulkImport.targetFolder(folder: '/School')),
        findsOneWidget,
      );
      // the group, the long name and the note
      expect(addButton(3), findsOneWidget);

      Future<void> scrollThrough() async {
        for (var i = 0; i < 4; i++) {
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -400),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 4000));
        await tester.pumpAndSettle();
      }

      await scrollThrough();
      await tester.tap(find.text(t.bulkImport.separate));
      await tester.pumpAndSettle();
      expect(addButton(4), findsOneWidget);
      await scrollThrough();

      await tester.tap(find.text(t.bulkImport.single));
      await tester.pumpAndSettle();
      expect(addButton(2), findsOneWidget);
      await scrollThrough();
    });
  }

  testWidgets('Files can be unticked and taken out of a group', (tester) async {
    setSize(tester, const Size(800, 1600));
    await pumpPage(tester, _picked);
    const name = 'Listening Unit 10 Set 2.pdf';

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, name),
        matching: find.byTooltip(t.bulkImport.fileOptions),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.bulkImport.takeOut));
    await tester.pumpAndSettle();
    expect(addButton(4), findsOneWidget);

    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    expect(addButton(3), findsOneWidget);
  });

  testWidgets('Adding shows a summary with reasons', (tester) async {
    setSize(tester, const Size(400, 800));
    late final PickedFiles files;
    await tester.runAsync(() async {
      final good = File(p.join(dir.path, 'picked', 'good.sbn2'));
      await good.create(recursive: true);
      await good.writeAsBytes(
        BsonCodec.serialize({'v': 19, 'z': <Object>[]}).byteList,
      );
      final broken = File(p.join(dir.path, 'picked', 'broken.sbn2'));
      await broken.writeAsBytes([1, 2, 3]);
      files = PickedFiles(
        files: [
          ImportFile(name: 'good.sbn2', location: good.path),
          ImportFile(name: 'broken.sbn2', location: broken.path),
          file('song.mp3'),
        ],
      );
    });
    await pumpPage(tester, files);

    final button = tester.widget<FilledButton>(addButton(2));
    await tester.runAsync(() async => button.onPressed!());
    for (var i = 0; i < 200; i++) {
      if (find.text(t.bulkImport.finished).evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(find.text(t.bulkImport.added(n: 1)), findsOneWidget);
    expect(find.text(t.bulkImport.failed(n: 1)), findsOneWidget);
    expect(find.text(t.bulkImport.errors.corrupt), findsOneWidget);
    expect(find.text(t.bulkImport.unsupportedType), findsOneWidget);
    expect(FileManager.doesFileExist('/School/good.sbn2'), isTrue);
    expect(FileManager.doesFileExist('/School/broken.sbn2'), isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(1280, 800), Size(400, 800)])
    testWidgets('The merge dialog fits at $size', (tester) async {
      setSize(tester, size);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: MergeNotesDialog(
                notePaths: [
                  '/School/Reading Unit 3',
                  '/School/Listening Unit 3',
                  for (var i = 0; i < 10; i++) '/$i $_longName',
                ],
                unselectNotes: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Reading Unit 3'), findsWidgets);
    });
}
