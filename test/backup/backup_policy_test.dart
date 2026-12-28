import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/file_manager/trash_manager.dart';

void main() {
  group('isBackupDue', () {
    final now = DateTime.utc(2026, 12, 28, 12);

    test('off never runs', () {
      expect(
        isBackupDue(
          schedule: .off,
          lastBackup: null,
          now: now,
          changedSinceLastBackup: true,
        ),
        isFalse,
      );
    });

    test('nothing changed means skip', () {
      expect(
        isBackupDue(
          schedule: .daily,
          lastBackup: null,
          now: now,
          changedSinceLastBackup: false,
        ),
        isFalse,
      );
    });

    test('never backed up and changed means due', () {
      expect(
        isBackupDue(
          schedule: .weekly,
          lastBackup: null,
          now: now,
          changedSinceLastBackup: true,
        ),
        isTrue,
      );
    });

    test('daily respects its interval', () {
      expect(
        isBackupDue(
          schedule: .daily,
          lastBackup: now.subtract(const Duration(hours: 23)),
          now: now,
          changedSinceLastBackup: true,
        ),
        isFalse,
      );
      expect(
        isBackupDue(
          schedule: .daily,
          lastBackup: now.subtract(const Duration(days: 1)),
          now: now,
          changedSinceLastBackup: true,
        ),
        isTrue,
      );
    });

    test('weekly respects its interval', () {
      expect(
        isBackupDue(
          schedule: .weekly,
          lastBackup: now.subtract(const Duration(days: 6)),
          now: now,
          changedSinceLastBackup: true,
        ),
        isFalse,
      );
      expect(
        isBackupDue(
          schedule: .weekly,
          lastBackup: now.subtract(const Duration(days: 7)),
          now: now,
          changedSinceLastBackup: true,
        ),
        isTrue,
      );
    });
  });

  test('a wrong clock never postpones backups', () {
    final now = DateTime.utc(2026, 12, 28);
    expect(
      isBackupDue(
        schedule: .daily,
        lastBackup: now.add(const Duration(days: 365)),
        now: now,
        changedSinceLastBackup: true,
      ),
      isTrue,
    );
  });

  test('a failed backup is tried again, but not right away', () {
    final now = DateTime.utc(2026, 12, 28, 12);
    bool isDue(Duration sinceFailure) => isBackupDue(
      schedule: .daily,
      lastBackup: now.subtract(const Duration(days: 3)),
      lastFailure: now.subtract(sinceFailure),
      now: now,
      changedSinceLastBackup: true,
    );
    expect(isDue(const Duration(hours: 1)), isFalse);
    expect(isDue(backupRetryDelay), isTrue);
  });

  group('backupsToDelete', () {
    List<int> toDelete(List<int> backups, int keep) => backupsToDelete(
      backups,
      keep: keep,
      // negative numbers are incomplete backups
      isComplete: (backup) => backup >= 0,
    );

    test('keeps the newest N', () {
      expect(toDelete([5, 4, 3, 2, 1, 0], 5), [0]);
      expect(toDelete([3, 2, 1], 5), isEmpty);
    });

    test('never deletes everything', () {
      expect(toDelete([3, 2, 1], 0), [2, 1]);
    });

    test('incomplete backups never push out complete ones', () {
      expect(toDelete([-9, -8, -7, 3, 2], 2), [-7]);
    });
  });

  group('BackupFileName', () {
    test('round trips', () {
      final name = BackupFileName(
        createdAt: DateTime(2026, 1, 2, 3, 4, 5),
        tag: 'abcd1234',
        isComplete: false,
      ).toString();
      expect(name, 'saber-backup-20260102-030405-abcd1234-incomplete.zip');
      final parsed = BackupFileName.tryParse(name)!;
      expect(parsed.createdAt, DateTime(2026, 1, 2, 3, 4, 5));
      expect(parsed.tag, 'abcd1234');
      expect(parsed.isComplete, isFalse);
    });

    test('rejects files the app did not make', () {
      expect(BackupFileName.tryParse('holiday.zip'), isNull);
      expect(BackupFileName.tryParse('saber-backup.zip'), isNull);
      expect(
        BackupFileName.tryParse(
          'saber-backup-20260102-030405-abcd1234 (1).zip',
        ),
        isNull,
      );
    });
  });

  group('unsafeEntryReason', () {
    test('accepts notes, assets and folders', () {
      expect(unsafeEntryReason('Notlar/a.sbn2'), isNull);
      expect(unsafeEntryReason('Işık/a.sbn2.0'), isNull);
      expect(unsafeEntryReason('.todo.sbn2'), isNull);
      expect(unsafeEntryReason('a..b/c.sbn'), isNull);
    });

    test('rejects zip slip, odd paths and the trash', () {
      for (final name in [
        '',
        '../evil.sbn2',
        'a/../../evil.sbn2',
        'a/.. /evil.sbn2',
        '/etc/x.sbn2',
        'C:/x.sbn2',
        r'a\..\x.sbn2',
        'a//x.sbn2',
        'a/./x.sbn2',
        'a\x00.sbn2',
        '${TrashManager.directoryName}/x.sbn2',
        '.Saber_Trash./x.sbn2',
      ]) {
        expect(unsafeEntryReason(name), isNotNull, reason: name);
      }
    });

    test('knows the name of the trash folder', () {
      expect(backupExcludedFolder, TrashManager.directoryName);
    });
  });

  test('parseNoteFile', () {
    expect(parseNoteFile('f/a.sbn2'), (main: 'f/a.sbn2', asset: null));
    expect(parseNoteFile('a.sbn.12'), (main: 'a.sbn', asset: 12));
    expect(parseNoteFile('a.sbn2.3.sbn2'), (
      main: 'a.sbn2.3.sbn2',
      asset: null,
    ));
    expect(parseNoteFile('a.sbn2.p'), isNull);
    expect(parseNoteFile('a.sbn2.01'), isNull);
    expect(parseNoteFile('a.exe'), isNull);
  });

  group('BackupManifest', () {
    test('round trips', () {
      final manifest = BackupManifest(
        appVersion: '1.0.0',
        createdAt: DateTime.utc(2026, 12, 28),
        noteCount: 3,
        failedNotes: const ['a.sbn2'],
      );
      final back = BackupManifest.fromJson(
        jsonDecode(jsonEncode(manifest.toJson())),
      );
      expect(back.noteCount, 3);
      expect(back.appVersion, '1.0.0');
      expect(back.createdAt, DateTime.utc(2026, 12, 28));
      expect(back.failedNotes, ['a.sbn2']);
      expect(back.isComplete, isFalse);
    });

    test('rejects newer formats and other JSON', () {
      expect(
        () => BackupManifest.fromJson({'app': 'saber', 'formatVersion': 99}),
        throwsA(isA<NewerBackupException>()),
      );
      expect(
        () => BackupManifest.fromJson({'app': 'saber', 'formatVersion': 1}),
        throwsFormatException,
      );
      expect(() => BackupManifest.fromJson([1]), throwsFormatException);
    });
  });
}
