import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/home_layout_button.dart';
import 'package:saber/components/home/home_side_menu.dart';
import 'package:saber/data/editor/first_page_background.dart';
import 'package:saber/data/file_manager/favourites.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/home/browse.dart';
import 'package:saber/pages/home/home.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('saber_home_library_test');
    await FileManager.init(
      documentsDirectory: dir.path,
      shouldWatchRootDirectory: false,
    );
    stows.favouriteNotes.value = [];
    stows.trashedFavourites.value = [];
    stows.sentryConsent.value = .granted;
  });

  tearDown(() => dir.delete(recursive: true));

  Future<void> createNote(String path) async {
    final file = FileManager.getFile('$path.sbn2');
    await file.create(recursive: true);
    await file.writeAsBytes([1]);
  }

  group('Favourites', () {
    test('follow a renamed or moved note', () async {
      await createNote('/a');
      Favourites.set('/a', true);

      await FileManager.moveFile('/a.sbn2', 'b.sbn2');
      expect(stows.favouriteNotes.value, ['/b']);

      await FileManager.moveFile('/b.sbn2', '/folder/b.sbn2');
      expect(stows.favouriteNotes.value, ['/folder/b']);
    });

    test('follow a renamed folder', () async {
      await createNote('/old/inner/a');
      Favourites.set('/old/inner/a', true);

      await FileManager.renameDirectory('/old', 'new');
      expect(stows.favouriteNotes.value, ['/new/inner/a']);
    });

    test('are removed when a note is deleted', () async {
      await createNote('/a');
      Favourites.set('/a', true);

      await FileManager.deleteFile('/a.sbn2');
      expect(stows.favouriteNotes.value, isEmpty);
    });

    test('are kept through the trash and restore', () async {
      await createNote('/a');
      Favourites.set('/a', true);

      await TrashManager.trashNotes(['/a']);
      expect(stows.favouriteNotes.value, isEmpty);

      // A new note with the same name isn't a favourite
      await createNote('/a');
      expect(Favourites.contains('/a'), isFalse);

      final item = (await TrashManager.listItems()).single;
      final restored = await TrashManager.restore(item.id);
      expect(restored, isNot('/a.sbn2'));
      expect(stows.favouriteNotes.value, [
        restored!.substring(0, restored.length - '.sbn2'.length),
      ]);
      expect(stows.trashedFavourites.value, isEmpty);
    });

    test('are forgotten when deleted forever', () async {
      await createNote('/folder/a');
      Favourites.set('/folder/a', true);

      await TrashManager.trashDirectory('/folder');
      final item = (await TrashManager.listItems()).single;
      await TrashManager.deleteForever([item.id]);

      expect(stows.favouriteNotes.value, isEmpty);
      expect(stows.trashedFavourites.value, isEmpty);
    });
  });

  group('NoteIndex', () {
    test('lists notes in all folders, without assets or the trash', () async {
      await createNote('/a');
      await createNote('/folder/deep/b');
      await createNote('/_whiteboard');
      await createNote('/deleted');
      await TrashManager.trashNotes(['/deleted']);
      await FileManager.getFile('/a.sbn2.p').writeAsBytes([1]);

      final notes = await NoteIndex.scan();
      expect(notes.keys, unorderedEquals(['/a', '/folder/deep/b']));
    });

    test('searches names, ignoring case and Turkish i', () {
      const paths = ['/Işık/Fizik', '/İngilizce', '/ısı', '/Kimya'];
      expect(NoteIndex.search(paths, 'fiz'), ['/Işık/Fizik']);
      expect(NoteIndex.search(paths, 'ingilizce'), ['/İngilizce']);
      expect(NoteIndex.search(paths, 'ISI'), ['/ısı']);
      // only names are searched, not folders
      expect(NoteIndex.search(paths, 'ışık'), isEmpty);
    });
  });

  test('readFirstPageImages', () async {
    final file = FileManager.getFile('/images.sbn2');
    final bson = BsonCodec.serialize({
      'v': 19,
      'z': [
        {
          'w': 1000.0,
          'h': 1400.0,
          's': [
            {
              'p': BsonBinary.from([1, 2, 3]),
            },
          ],
          'i': [
            {'e': '.png', 'v': true, 'x': 10.0, 'y': 20, 'w': 30.0, 'h': 40.0},
            {'v': false, 'x': 1.0, 'y': 2.0, 'w': 3.0, 'h': 4.0},
          ],
        },
      ],
    });
    await file.writeAsBytes(bson.byteList);

    final images = readFirstPageImages(file)!;
    expect(images.pageWidth, 1000);
    expect(images.images, [
      (rect: const Rect.fromLTWH(10, 20, 30, 40), invertible: true),
      (rect: const Rect.fromLTWH(1, 2, 3, 4), invertible: false),
    ]);
  });

  group('Home page does not overflow', () {
    for (final size in const [Size(1280, 800), Size(800, 1280), Size(400, 800)])
      for (final layout in const [HomeLayout.shelf, HomeLayout.list])
        testWidgets('at $size as ${layout.name}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          stows.homeLayout.value = layout;
          addTearDown(
            () => stows.homeLayout.value = stows.homeLayout.defaultValue,
          );
          BrowsePage.overrideChildren = DirectoryChildren(
            const ['a folder with a very long name which needs two lines'],
            const ['a note with a very long name which needs two lines', 'b'],
          );
          addTearDown(() => BrowsePage.overrideChildren = null);

          await tester.pumpWidget(
            TranslationProvider(
              child: const MaterialApp(
                home: HomePage(subpage: HomePage.browseSubpage, path: null),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('b'), findsOneWidget);

          if (size.width < 600) {
            expect(find.byType(HomeSideMenu), findsNothing);
            tester
                .state<ScaffoldState>(
                  find
                      .ancestor(
                        of: find.byType(CustomScrollView),
                        matching: find.byType(Scaffold),
                      )
                      .first,
                )
                .openDrawer();
            await tester.pumpAndSettle();
          }
          expect(find.byType(HomeSideMenu), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
  });
}
