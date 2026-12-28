import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_scheduler.dart';
import 'package:saber/data/flavor_config.dart';

import 'backup_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlavorConfig.setup();

  late BackupTestFolders folders;

  setUp(() {
    folders = BackupTestFolders();
    // Its own folder, as other tests may run at the same time
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => folders.root.path,
        );
  });
  tearDown(() => folders.delete());

  List<String> backups() {
    final folder = Directory('${folders.root.path}/SaberBackups');
    if (!folder.existsSync()) return [];
    return [
      for (final entity in folder.listSync())
        if (entity.path.endsWith('.zip')) entity.path,
    ];
  }

  // One test, since BackupManager.instance remembers its folder
  test('the background task only uses the settings it was given', () async {
    folders.writeNote('a.sbn2', [1]);
    BackupManager.instance.resetCheck();

    expect(await BackupScheduler.runInBackground(null), isTrue);
    expect(await BackupScheduler.runInBackground({'keep': 'x'}), isTrue);
    await BackupScheduler.runInBackground(
      folders.settings(schedule: .off).toMap(),
    );
    expect(backups(), isEmpty);

    await BackupScheduler.runInBackground(folders.settings().toMap());
    expect(backups(), hasLength(1));

    // Not due again
    BackupManager.instance.resetCheck();
    folders.writeNote('a.sbn2', [2, 2]);
    await BackupScheduler.runInBackground(folders.settings().toMap());
    expect(backups(), hasLength(1));
  });
}
