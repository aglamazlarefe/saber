import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/backup/backup_page.dart';
import 'package:saber/pages/backup/restore_page.dart';

import '../utils/test_mock_channel_handlers.dart';
import 'backup_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  const longName =
      'a folder with a long name/a note with a very long name '
      'which certainly needs more than one line on a phone';

  late BackupTestFolders folders;

  setUp(() async {
    folders = BackupTestFolders();
    await FileManager.init(
      documentsDirectory: folders.notes.path,
      shouldWatchRootDirectory: false,
    );
    folders
      ..writeNote('a.sbn2', [1])
      ..writeNote('$longName.sbn2', [1]);
    debugRunBackupsInIsolate = false;
  });
  tearDown(() {
    debugRunBackupsInIsolate = true;
    debugAfterCopy = null;
    folders.delete();
  });

  Future<void> pumpPage(WidgetTester tester, Widget page, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: ThemeData(splashFactory: InkSplash.splashFactory),
          home: page,
        ),
      ),
    );
    await tester.pump();
  }

  /// Makes a backup, which needs real time to pass.
  Future<BackupManager> createManager(
    WidgetTester tester, {
    FakeRemoteStore? remote,
  }) async {
    final manager = BackupManager(
      folder: folders.backups,
      remote: remote ?? FakeRemoteStore(),
      isOnWifi: () async => true,
      quietPeriod: const Duration(milliseconds: 50),
    );
    await tester.runAsync(() => manager.backUp(folders.settings()));
    return manager;
  }

  Future<void> scrollThrough(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  }

  for (final size in const [Size(1280, 800), Size(400, 800)])
    for (final locale in const [AppLocale.en, AppLocale.tr])
      group('At $size in ${locale.name}', () {
        setUp(() => LocaleSettings.setLocale(locale));
        tearDown(() => LocaleSettings.setLocale(.en));

        testWidgets('the page does not overflow', (tester) async {
          final manager = await createManager(tester);
          await pumpPage(tester, BackupPage(manager: manager), size);
          expect(tester.takeException(), isNull);
          expect(find.text(t.backup.backUpNow), findsOneWidget);
          expect(
            find.textContaining(t.backup.status.complete(n: 2)),
            findsOneWidget,
          );
          await scrollThrough(tester);
        });

        testWidgets('an incomplete backup is not shown as complete', (
          tester,
        ) async {
          var length = 1;
          debugAfterCopy = (name) {
            if (name == 'a.sbn2') {
              folders.writeNote(name, List.filled(++length, 1));
            }
          };
          final manager = await createManager(tester);
          await pumpPage(tester, BackupPage(manager: manager), size);
          expect(
            find.textContaining(t.backup.status.incomplete),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.check_circle), findsNothing);
          await scrollThrough(tester);
        });

        testWidgets('the restore page does not overflow', (tester) async {
          final manager = await createManager(tester);
          final zip = manager.localBackups.value!.single.file;
          final contents = readBackup(zip.path);
          await pumpPage(
            tester,
            RestorePage(manager: manager, zip: zip, contents: contents),
            size,
          );
          expect(tester.takeException(), isNull);
          expect(find.text(t.backup.restore.restoreAll(n: 2)), findsOneWidget);

          await tester.tap(find.widgetWithText(CheckboxListTile, 'a'));
          await tester.pump();
          expect(
            find.text(t.backup.restore.restoreSelected(n: 1)),
            findsOneWidget,
          );
          await scrollThrough(tester);
        });
      });

  testWidgets('says that Drive is not set up in this build', (tester) async {
    final manager = await createManager(
      tester,
      remote: FakeRemoteStore(isConfigured: false, account: null),
    );
    await pumpPage(tester, BackupPage(manager: manager), const Size(800, 3000));
    expect(find.text(t.backup.drive.notConfigured), findsOneWidget);
    expect(find.text(t.backup.drive.signIn), findsNothing);
  });

  testWidgets('signs in, and says that backups are not encrypted', (
    tester,
  ) async {
    final remote = FakeRemoteStore(account: null);
    final manager = await createManager(tester, remote: remote);
    // The upload after signing in needs real time
    manager.progress.value = (phase: .copying, value: 0.5);
    await pumpPage(tester, BackupPage(manager: manager), const Size(800, 3000));
    expect(find.text(t.backup.phases.copying), findsOneWidget);
    expect(find.text(t.backup.drive.notEncrypted), findsOneWidget);
    await tester.tap(find.text(t.backup.drive.signIn));
    await tester.pump();
    await tester.pump();
    expect(find.text('user@example.com'), findsOneWidget);
    expect(find.text(t.backup.drive.signOut), findsOneWidget);
  });

  testWidgets('restores from the page', (tester) async {
    final manager = await createManager(tester);
    final zip = manager.localBackups.value!.single.file;
    File('${folders.notes.path}/a.sbn2').deleteSync();
    await pumpPage(
      tester,
      RestorePage(manager: manager, zip: zip, contents: readBackup(zip.path)),
      const Size(800, 800),
    );
    stows.recentFiles.value = [];
    await tester.runAsync(() async {
      await tester.tap(find.text(t.backup.restore.restoreAll(n: 2)));
      for (var i = 0; i < 100 && !folders.hasNote('a.sbn2'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      while (manager.progress.value != null) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(folders.readNote('a.sbn2'), [1]);
    expect(find.textContaining(t.backup.restore.done), findsOneWidget);
    expect(
      find.textContaining(t.backup.restore.restored(n: 1)),
      findsOneWidget,
    );
    expect(
      find.textContaining(t.backup.restore.identical(n: 1)),
      findsOneWidget,
    );
  });
}
