import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_lock.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/backup_scheduler.dart';
import 'package:saber/data/backup/backup_state.dart';
import 'package:saber/data/backup/remote_backup.dart';
import 'package:saber/data/flavor_config.dart';

import '../utils/test_mock_channel_handlers.dart';
import 'backup_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late BackupTestFolders folders;
  late FakeRemoteStore remote;
  late BackupManager manager;
  late DateTime now;
  late bool isOnWifi;

  BackupManager createManager() => BackupManager(
    folder: folders.backups,
    remote: remote,
    isOnWifi: () async => isOnWifi,
    now: () => now,
    quietPeriod: const Duration(milliseconds: 50),
  );

  setUp(() {
    folders = BackupTestFolders();
    remote = FakeRemoteStore();
    now = DateTime(2026, 12, 28, 12);
    isOnWifi = true;
    manager = createManager();
    // So that the hooks work
    debugRunBackupsInIsolate = false;
  });
  tearDown(() {
    debugRunBackupsInIsolate = true;
    debugAfterCopy = null;
    debugBeforeVerify = null;
    folders.delete();
  });

  /// Changes a note and makes a backup a day later.
  Future<BackupRunResult> changeAndBackUp({int keep = 5}) {
    now = now.add(const Duration(days: 1));
    folders.writeNote('a.sbn2', [now.day, now.month]);
    return manager.backUp(folders.settings(keep: keep));
  }

  test('makes a backup in another isolate', () async {
    debugRunBackupsInIsolate = true;
    folders.writeNote('folder/a.sbn2', [1]);
    expect(await manager.backUp(folders.settings()), BackupRunResult.created);

    final state = manager.state.value!;
    expect(state.lastOutcome, BackupOutcome.complete);
    expect(state.noteCount, 1);
    expect(manager.localBackups.value!.single.name, state.fileName);
    expect(manager.progress.value, isNull);
    expect(Directory('${folders.backups.path}/work').existsSync(), isFalse);
    expect(File('${folders.backups.path}/lock').existsSync(), isFalse);
  });

  test('skips the backup if nothing has changed', () async {
    folders.writeNote('a.sbn2', [1]);
    expect(await manager.backUp(folders.settings()), BackupRunResult.created);
    expect(await manager.backUp(folders.settings()), BackupRunResult.unchanged);
    expect(folders.backupFiles, hasLength(1));

    // unless the last backup is gone
    await manager.deleteLocal(manager.localBackups.value!.single);
    expect(await manager.backUp(folders.settings()), BackupRunResult.created);
  });

  test('never makes an empty backup', () async {
    folders.writeNote('.saber_trash/1/files/a.sbn2', [1]);
    expect(await manager.backUp(folders.settings()), BackupRunResult.failed);
    expect(manager.state.value!.lastError, BackupErrorKind.noNotes);
    expect(folders.backupFiles, isEmpty);
  });

  test('keeps the last N, and files it did not make', () async {
    await changeAndBackUp();
    final other = File('${folders.backups.path}/holiday.zip')
      ..writeAsBytesSync([1]);
    final damaged = File(
      '${folders.backups.path}/saber-backup-20200101-000000-abcdefgh.zip',
    )..writeAsBytesSync([1]);
    for (var i = 0; i < 4; i++) {
      await changeAndBackUp(keep: 3);
    }
    expect(manager.localBackups.value, hasLength(3));
    expect(
      manager.localBackups.value!.first.createdAt.isAtSameMomentAs(now),
      isTrue,
    );
    expect(other.existsSync(), isTrue);
    expect(damaged.existsSync(), isTrue);
  });

  test('a backup from the future does not replace new ones', () async {
    now = DateTime(2030);
    await changeAndBackUp(keep: 1);
    now = DateTime(2026);
    expect(await changeAndBackUp(keep: 1), BackupRunResult.created);
    expect(folders.backupFiles.single, contains('-2026'));
  });

  test('a damaged new backup deletes nothing', () async {
    await changeAndBackUp(keep: 1);
    final before = folders.backupFiles;

    debugBeforeVerify = (path) => File(path).writeAsBytesSync([1, 2, 3]);
    expect(await changeAndBackUp(keep: 1), BackupRunResult.failed);
    expect(folders.backupFiles, before);
    final state = manager.state.value!;
    expect(state.lastOutcome, BackupOutcome.failed);
    expect(state.lastError, BackupErrorKind.verificationFailed);
    expect(state.fileName, before.single);
  });

  test('an incomplete backup is reported and deletes nothing', () async {
    await changeAndBackUp(keep: 1);
    final complete = folders.backupFiles.single;
    final lastComplete = manager.state.value!.lastComplete;

    folders.writeNote('b.sbn2', [1]);
    var size = 1;
    debugAfterCopy = (name) {
      if (name == 'b.sbn2') folders.writeNote(name, List.filled(++size, 1));
    };
    expect(await changeAndBackUp(keep: 1), BackupRunResult.createdIncomplete);
    expect(folders.backupFiles, hasLength(2));
    expect(folders.backupFiles, contains(complete));
    final state = manager.state.value!;
    expect(state.lastOutcome, BackupOutcome.incomplete);
    expect(state.failedNotes, ['b.sbn2']);
    expect(state.lastComplete, lastComplete);
  });

  group('Uploads', () {
    test('keep the last N of this installation only', () async {
      final other = remote.add(
        'saber-backup-20200101-000000-otherone.zip',
        createdAt: DateTime(2020),
      );
      for (var i = 0; i < 4; i++) {
        await changeAndBackUp(keep: 2);
      }
      expect(remote.backups, hasLength(3));
      expect(remote.backups, contains(other));
      expect(manager.state.value!.pendingUpload, isNull);
      expect(manager.state.value!.lastUpload, now);
    });

    test('keep old remote backups if they fail', () async {
      await changeAndBackUp(keep: 1);
      final before = [...remote.backups];

      remote.uploadError = const RemoteBackupException(.quotaExceeded);
      expect(await changeAndBackUp(keep: 1), BackupRunResult.created);
      expect(remote.backups, before);
      var state = manager.state.value!;
      expect(state.lastOutcome, BackupOutcome.complete);
      expect(state.uploadError, RemoteBackupErrorKind.quotaExceeded);
      expect(state.pendingUpload, state.fileName);

      remote.uploadError = null;
      expect(await manager.uploadPending(folders.settings(keep: 1)), isTrue);
      state = manager.state.value!;
      expect(state.uploadError, isNull);
      expect(state.pendingUpload, isNull);
      expect(remote.backups.single.name, state.fileName);
    });

    test('wait for Wi-Fi', () async {
      isOnWifi = false;
      await changeAndBackUp();
      expect(remote.backups, isEmpty);
      expect(manager.state.value!.pendingUpload, isNotNull);

      await manager.uploadPending(folders.settings(onlyOnWifi: false));
      expect(remote.backups, hasLength(1));
    });

    test('can be downloaded again', () async {
      folders.writeNote('a.sbn2', [1]);
      await manager.backUp(folders.settings());
      final zip = await manager.download(remote.backups.single);
      final contents = await BackupManager.readContents(zip!);
      expect(contents.notes.single.main, 'a.sbn2');
      await BackupManager.clearImportFolder();
      expect(zip.existsSync(), isFalse);
    });
  });

  group('runIfDue', () {
    test('follows the schedule', () async {
      folders.writeNote('a.sbn2', [1]);
      await manager.runIfDue(folders.settings(schedule: .off));
      expect(folders.backupFiles, isEmpty);

      await manager.runIfDue(folders.settings());
      expect(folders.backupFiles, hasLength(1));

      folders.writeNote('a.sbn2', [2, 2]);
      now = now.add(const Duration(hours: 23));
      await manager.runIfDue(folders.settings());
      expect(folders.backupFiles, hasLength(1));

      now = now.add(const Duration(hours: 1));
      await manager.runIfDue(folders.settings());
      expect(folders.backupFiles, hasLength(2));
    });

    test('uploads a backup which is still waiting', () async {
      isOnWifi = false;
      folders.writeNote('a.sbn2', [1]);
      await manager.runIfDue(folders.settings());
      expect(remote.backups, isEmpty);

      isOnWifi = true;
      now = now.add(const Duration(hours: 1));
      await manager.runIfDue(folders.settings());
      expect(remote.backups, hasLength(1));
    });

    test('does nothing while another isolate makes a backup', () async {
      folders.writeNote('a.sbn2', [1]);
      final lock = await BackupLock.tryAcquire(
        File('${folders.backups.path}/lock'),
      );
      expect(await manager.backUp(folders.settings()), BackupRunResult.busy);
      await manager.runIfDue(folders.settings());
      expect(folders.backupFiles, isEmpty);

      lock!.release();
      await manager.runIfDue(folders.settings());
      expect(folders.backupFiles, hasLength(1));
    });
  });

  test('settings survive being handed to the background task', () async {
    final settings = folders.settings(schedule: .weekly, keep: 3);
    final parsed = BackupSettings.tryParse(settings.toMap())!;
    expect(parsed.toMap(), settings.toMap());
    expect(BackupSettings.tryParse(null), isNull);
    expect(await BackupScheduler.runInBackground(null), isTrue);
  });

  test('an unreadable state file is replaced', () async {
    folders.writeNote('a.sbn2', [1]);
    folders.backups.createSync();
    File('${folders.backups.path}/state.json').writeAsStringSync('{');
    expect(await manager.backUp(folders.settings()), BackupRunResult.created);
    expect(await manager.readStateForTest(), isNotNull);
  });
}
