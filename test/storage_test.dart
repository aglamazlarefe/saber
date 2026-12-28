import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/storage/storage_cleaner.dart';
import 'package:saber/data/storage/storage_files.dart';
import 'package:saber/data/storage/storage_report.dart';
import 'package:saber/data/storage/storage_scanner.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/storage/storage_page.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  late Directory dir;
  late String root;
  late String temp;

  // Creation times can't be changed, so tests look from the future instead
  final later = DateTime.now().add(const Duration(days: 8));

  setUp(() async {
    TrashManager.resetQueueForTest();
    dir = Directory.systemTemp.createTempSync('saber_storage_test');
    root = '${dir.path}/docs/Saber';
    temp = '${dir.path}/temp';
    Directory(root).createSync(recursive: true);
    Directory(temp).createSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => switch (call.method) {
            'getApplicationDocumentsDirectory' => '${dir.path}/docs',
            'getTemporaryDirectory' => temp,
            _ => '${dir.path}/support',
          },
        );
    await FileManager.init(
      documentsDirectory: root,
      shouldWatchRootDirectory: false,
    );
    stows.sentryConsent.value = .granted;
  });

  tearDown(() {
    OpenNotes.instance.clearForTest();
    dir.deleteSync(recursive: true);
  });

  void writeAbsolute(String path, int size) => File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(List.filled(size, 1));
  void write(String path, int size) => writeAbsolute('$root$path', size);
  bool exists(String path) => File('$root$path').existsSync();

  Future<StorageReport> scan({DateTime? now}) async =>
      (await StorageScanner(now: now ?? later).run())!;
  Future<CleanupResult> clean(StorageReport report, {DateTime? now}) =>
      StorageCleaner.clean(report, report.cleanup, now: now ?? later);

  group('scan', () {
    test('categories add up and notes include their assets', () async {
      write('/a.sbn2', 100);
      write('/a.sbn2.0', 1000);
      write('/a.sbn2.1', 2000);
      write('/a.sbn2.p', 10);
      write('/folder/b.sbn', 500);
      write('/_whiteboard.sbn2', 7);
      write('/config.sbc', 3);
      write('/old.sbn2', 40);
      await TrashManager.trashNotes(['/old']);
      writeAbsolute('${dir.path}/docs/SaberBackups/backup.zip', 5000);
      writeAbsolute('$temp/bulk_import/1-x/0/source.pdf', 70);
      // not from the app
      writeAbsolute('$temp/unknown/file', 9);

      final report = await scan();
      expect(report.sizeOf(.notes), 607);
      expect(report.sizeOf(.assets), 3000);
      expect(report.sizeOf(.covers), 10);
      expect(report.sizeOf(.trash), greaterThan(40));
      expect(report.sizeOf(.temporary), 70);
      expect(report.sizeOf(.backups), 5000);
      expect(report.sizeOf(.other), 3);
      expect(
        report.total,
        607 + 3000 + 10 + report.sizeOf(.trash) + 70 + 5000 + 3,
      );
      expect(report.incomplete, isFalse);

      expect([for (final note in report.notes) note.path], ['/a', '/folder/b']);
      expect(report.notes.first.size, 3110);
      expect(report.notes.last.folder, 'folder');
      expect(report.notes.last.name, 'b');
    });

    test('backups inside the notes folder are only counted once', () async {
      await FileManager.init(
        documentsDirectory: '${dir.path}/docs',
        shouldWatchRootDirectory: false,
      );
      writeAbsolute('${dir.path}/docs/SaberBackups/x.sbn2.p', 50);
      final report = await scan();
      expect(report.total, 50);
      expect(report.sizeOf(.backups), 50);
      expect(report.cleanup, isEmpty);
    });

    test('a missing folder is empty', () async {
      Directory(root).deleteSync();
      expect((await scan()).total, 0);
    });

    test('can be cancelled', () async {
      write('/a.sbn2', 1);
      final scanner = StorageScanner();
      final result = scanner.run();
      scanner.cancel();
      expect(await result, isNull);
    });

    test('finds only old orphans', () async {
      write('/a.sbn2', 1);
      write('/a.sbn2.0', 1);
      write('/a.sbn2.p', 1);
      // the cover of an old note has the new extension
      write('/b.sbn', 1);
      write('/b.sbn2.p', 1);
      write('/folder/gone.sbn2.p', 20);
      write('/parts.sbn2.0', 30);
      write('/parts.sbn2.1', 30);
      write('/parts.sbn2.p', 5);
      write('/_whiteboard.sbn2.p', 1);

      final report = await scan();
      final cover = report.cleanupOf(.covers).single;
      expect(cover.path, '/folder/gone');
      expect(cover.size, 20);
      final parts = report.cleanupOf(.parts).single;
      expect(parts.files, hasLength(3));
      expect(parts.size, 65);
      expect(report.cleanup, hasLength(2));

      expect((await scan(now: DateTime.now())).cleanup, isEmpty);
      // one recent file means that the others are needed too
      File('$root/parts.sbn2.1').setLastModifiedSync(later);
      expect((await scan()).cleanupOf(.parts), isEmpty);
    });

    test('ignores orphans which are open, trashed or synced', () async {
      write('/open.sbn2.p', 1);
      OpenNotes.instance.open('/open');
      write('/trashed.sbn2', 1);
      await TrashManager.trashNotes(['/trashed']);
      write('/trashed.sbn2.p', 1);
      expect((await scan()).cleanup, isEmpty);

      OpenNotes.instance.clearForTest();
      expect((await scan()).cleanup, hasLength(1));

      stows.url.value = 'https://example.com';
      stows.username.value = 'user';
      stows.ncPassword.value = 'password';
      stows.encPassword.value = 'password';
      addTearDown(() {
        stows.username.value = '';
        stows.ncPassword.value = '';
        stows.encPassword.value = '';
        stows.url.value = stows.url.defaultValue;
      });
      expect(stows.loggedIn, isTrue);
      expect((await scan()).cleanup, isEmpty);
    });

    test('ignores names which the app does not use', () async {
      write('/a.sbn2.12p', 1);
      write('/a.sbn2.x', 1);
      write('/.sbn2.p', 1);
      write('/photo.png', 1);
      // maybe the note in another format
      write('/packed.sbn2.gz', 1);
      write('/packed.sbn2.0', 1);
      write('/packed.sbn2.p', 1);
      final report = await scan();
      expect(report.cleanup, isEmpty);
      expect(report.sizeOf(.other), 5);
    });

    test('finds only our old temporary files', () async {
      writeAbsolute('$temp/bulk_import/1-x/0/source.pdf', 10);
      writeAbsolute('$temp/word_import/1-x/document.pdf', 20);
      writeAbsolute('$temp/word_import/$pid-x/document.pdf', 1);
      writeAbsolute('$temp/saber_backup_import/x/note.sbn2', 30);
      writeAbsolute('$temp/share.pdf', 1);
      writeAbsolute('$temp/file_picker/a.pdf', 1);

      final report = await scan();
      expect([
        for (final item in report.cleanup) item.size,
      ], unorderedEquals([10, 20, 30]));
      expect((await scan(now: DateTime.now())).cleanup, isEmpty);

      final result = await clean(report);
      expect(result.deleted, hasLength(3));
      expect(result.freedBytes, 60);
      expect(File('$temp/share.pdf').existsSync(), isTrue);
      expect(File('$temp/file_picker/a.pdf').existsSync(), isTrue);
      expect(
        File('$temp/word_import/$pid-x/document.pdf').existsSync(),
        isTrue,
      );
    });
  });

  group('clean-up', () {
    test('deletes covers and moves parts to the trash', () async {
      write('/a.sbn2', 1);
      write('/a.sbn2.0', 1);
      write('/gone.sbn2.p', 20);
      write('/parts.sbn2.0', 30);
      write('/parts.sbn2.1', 30);
      write('/unknown.txt', 1);
      writeAbsolute('${dir.path}/docs/SaberBackups/x.sbn2.p', 50);

      final result = await clean(await scan());
      expect(result.freedBytes, 20);
      expect(result.deleted.single.path, '/gone');
      expect(result.movedToTrash.single.path, '/parts');
      expect(result.skipped, isEmpty);
      expect(result.failed, isEmpty);

      expect(exists('/gone.sbn2.p'), isFalse);
      expect(exists('/parts.sbn2.0'), isFalse);
      for (final path in ['/a.sbn2', '/a.sbn2.0', '/unknown.txt']) {
        expect(exists(path), isTrue, reason: path);
      }
      expect(
        File('${dir.path}/docs/SaberBackups/x.sbn2.p').existsSync(),
        isTrue,
      );

      final item = (await TrashManager.listItems()).single;
      await TrashManager.restore(item.id);
      expect(File('$root/parts.sbn2.0').lengthSync(), 30);
      expect(File('$root/parts.sbn2.1').lengthSync(), 30);
    });

    test('skips what is used since the scan', () async {
      for (final name in ['opened', 'created', 'packed', 'fresh', 'more']) {
        write('/$name.sbn2.p', 1);
      }
      write('/parts.sbn2.0', 1);
      write('/other.sbn2.0', 1);
      final report = await scan();
      expect(report.cleanup, hasLength(7));

      OpenNotes.instance.open('/opened');
      write('/created.sbn2', 1);
      write('/packed.sbn2.gz', 1);
      File('$root/fresh.sbn2.p').setLastModifiedSync(later);
      write('/more.sbn2.0', 1);
      write('/parts.sbn2', 1);
      File('$root/other.sbn2.0').deleteSync();

      final result = await clean(report);
      expect(result.skipped, hasLength(7));
      expect(result.deleted, isEmpty);
      expect(result.movedToTrash, isEmpty);
      expect(result.freedBytes, 0);
      for (final path in [
        '/opened.sbn2.p',
        '/created.sbn2.p',
        '/packed.sbn2.p',
        '/fresh.sbn2.p',
        '/more.sbn2.p',
        '/parts.sbn2.0',
      ]) {
        expect(exists(path), isTrue, reason: path);
      }
    });

    test('does nothing after the notes folder was changed', () async {
      write('/gone.sbn2.p', 1);
      final report = await scan();
      FileManager.documentsDirectory = '${dir.path}/elsewhere';
      expect((await clean(report)).skipped, hasLength(1));
      expect(exists('/gone.sbn2.p'), isTrue);
    });

    test('refuses made-up items', () async {
      write('/a.sbn2', 1);
      write('/secret.txt', 1);
      write('/gone.sbn2.p', 1);
      final report = StorageReport(
        root: root,
        sizes: const {},
        notes: const [],
        cleanup: [
          const CleanupItem(
            kind: .covers,
            path: '/a',
            files: ['/a.sbn2'],
            size: 1,
          ),
          const CleanupItem(
            kind: .covers,
            path: '/x/../gone',
            files: ['/gone.sbn2.p'],
            size: 1,
          ),
          CleanupItem(kind: .temporary, path: '$root/secret.txt', size: 1),
          CleanupItem(kind: .temporary, path: temp, size: 1),
          CleanupItem(kind: .temporary, path: '$temp/bulk_import', size: 1),
        ],
        incomplete: false,
      );
      Directory('$temp/bulk_import').createSync();
      expect((await clean(report)).skipped, hasLength(5));
      expect(exists('/a.sbn2'), isTrue);
      expect(exists('/secret.txt'), isTrue);
      expect(exists('/gone.sbn2.p'), isTrue);
      expect(Directory('$temp/bulk_import').existsSync(), isTrue);
    });

    test('only touches leftover metadata in the trash', () async {
      write('/old.sbn2', 1);
      write('/old.sbn2.p', 1);
      await TrashManager.trashNotes(['/old']);
      final item = (await TrashManager.listItems()).single;
      final folder = '${TrashManager.rootPath}/${item.id}';
      write('$folder/$trashLeftoverName', 4);
      // the only record of where its files were
      write('${TrashManager.rootPath}/broken/$trashLeftoverName', 4);

      final result = await clean(await scan());
      expect(result.deleted.single.size, 4);
      expect(exists('$folder/$trashLeftoverName'), isFalse);
      expect(
        exists('${TrashManager.rootPath}/broken/$trashLeftoverName'),
        isTrue,
      );
      expect(await TrashManager.restore(item.id), '/old.sbn2');
      expect(exists('/old.sbn2.p'), isTrue);
    });

    test('never follows links', () async {
      final outside = Directory('${dir.path}/outside')..createSync();
      writeAbsolute('${outside.path}/gone.sbn2.p', 1);
      try {
        Link('$root/link').createSync(outside.path);
      } on FileSystemException {
        markTestSkipped('Links need extra permissions on Windows');
        return;
      }
      expect((await scan()).cleanup, isEmpty);
      final result = await clean(
        StorageReport(
          root: root,
          sizes: const {},
          notes: const [],
          cleanup: const [
            CleanupItem(
              kind: .covers,
              path: '/link/gone',
              files: ['/link/gone.sbn2.p'],
              size: 1,
            ),
          ],
          incomplete: false,
        ),
      );
      expect(result.skipped, hasLength(1));
      expect(File('${outside.path}/gone.sbn2.p').existsSync(), isTrue);
    });
  });

  group('StoragePage', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> open(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => StoragePage(now: later),
                ),
              ),
              child: const Text('open'),
            ),
          ),
          GoRoute(
            path: '/edit',
            builder: (_, state) => Scaffold(
              appBar: AppBar(),
              body: Text('editing ${state.uri.queryParameters['path']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp.router(
            // The default one needs a shader
            theme: ThemeData(splashFactory: InkRipple.splashFactory),
            routerConfig: router,
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await settle(tester);
    }

    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pump();
    }

    final cleanUpButton = find.byType(FilledButton);

    for (final locale in [AppLocale.en, AppLocale.tr]) {
      for (final size in const [
        Size(1280, 800),
        Size(800, 1280),
        Size(400, 800),
      ]) {
        testWidgets('fits $size in ${locale.languageCode}', (tester) async {
          await tester.runAsync(() => LocaleSettings.setLocale(locale));
          addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));
          final longName = 'Uzun bir not adı ' * 8;
          write('/klasör/$longName.sbn2', 3000);
          write('/gone.sbn2.p', 2000);
          write('/parts.sbn2.0', 2000);
          write('/photo.png', 1);
          write('$longName.sbn2'.replaceFirst('U', '/U'), 10);
          writeAbsolute('$temp/bulk_import/1-x/a.pdf', 2000);
          writeAbsolute('${dir.path}/docs/SaberBackups/a.zip', 5000);
          await tester.runAsync(() => TrashManager.trashNotes(['/$longName']));

          await open(tester, size);
          expect(find.text(t.storage.title), findsOne);
          await scrollTo(tester, cleanUpButton);
          await scrollTo(tester, find.byIcon(Icons.delete));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('cleans up after confirming', (tester) async {
      write('/a.sbn2', 1);
      write('/gone.sbn2.p', 20);
      write('/parts.sbn2.0', 30);
      await open(tester, const Size(1280, 800));

      Future<void> press(String action) async {
        await scrollTo(tester, cleanUpButton);
        await tester.tap(cleanUpButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text(action).last);
        await settle(tester);
      }

      await press(t.common.cancel);
      expect(exists('/gone.sbn2.p'), isTrue);

      await press(t.storage.cleanUp.button);
      expect(exists('/gone.sbn2.p'), isFalse);
      // parts are only touched if the user selects them
      expect(exists('/parts.sbn2.0'), isTrue);
      expect(find.text(t.storage.cleanUp.freed(size: '20 B')), findsOne);
      expect(find.text(t.storage.cleanUp.covers(n: 1)), findsNothing);
      expect(find.text(t.storage.cleanUp.parts(n: 1)), findsOne);
    });

    testWidgets('empties the trash after confirming', (tester) async {
      write('/a.sbn2', 1);
      await tester.runAsync(() => TrashManager.trashNotes(['/a']));
      await open(tester, const Size(1280, 800));

      final button = find.textContaining('${t.home.trash.emptyTrash} (');
      await scrollTo(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      // reading the trash needs real time
      await settle(tester);
      expect(find.text(t.home.trash.confirmEmpty), findsOne);
      await tester.tap(find.text(t.home.trash.emptyTrash).last);
      await settle(tester);
      expect(TrashManager.itemCount, 0);
      expect(button, findsNothing);
    });

    testWidgets('opens and deletes a note', (tester) async {
      write('/folder/a.sbn2', 1);
      write('/folder/a.sbn2.0', 99);
      write('/b.sbn2', 2);
      await open(tester, const Size(1280, 800));

      await scrollTo(tester, find.text('a'));
      expect(find.text('100 B'), findsOne);
      await tester.tap(find.text('a'));
      await settle(tester);
      expect(find.text('editing /folder/a'), findsOne);
      write('/folder/a.sbn2.1', 100);
      await tester.pageBack();
      await settle(tester);
      await scrollTo(tester, find.text('a'));
      expect(find.text('200 B'), findsOne);

      await tester.tap(find.byTooltip(t.storage.moveToTrash).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.home.deleteNoteDialog.delete));
      await settle(tester);
      expect(exists('/folder/a.sbn2'), isFalse);
      expect(TrashManager.itemCount, 1);
      expect(find.text('a'), findsNothing);
    });
  });
}
