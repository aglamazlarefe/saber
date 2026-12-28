import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/remote_backup.dart';

/// Temporary notes and backup folders.
class BackupTestFolders {
  new() : root = Directory.systemTemp.createTempSync('saber_backup_test') {
    notes.createSync();
    work.createSync();
  }

  final Directory root;

  late final notes = Directory('${root.path}/Saber');
  late final backups = Directory('${root.path}/Backups');
  late final work = Directory('${root.path}/work');

  String get zipPath => '${root.path}/test.zip';

  /// Writes a file that looks like it was last modified an hour ago.
  File writeNote(String name, List<int> bytes, {DateTime? modified}) =>
      File('${notes.path}/$name')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes)
        ..setLastModifiedSync(
          modified ?? DateTime.now().subtract(const Duration(hours: 1)),
        );

  List<int> readNote(String name) =>
      File('${notes.path}/$name').readAsBytesSync();

  bool hasNote(String name) => File('${notes.path}/$name').existsSync();

  /// All files in the notes folder, except the trash folder.
  List<String> get noteFiles => [
    for (final entity in notes.listSync(recursive: true))
      if (entity is File)
        if (entity.path.substring(notes.path.length + 1).replaceAll('\\', '/')
            case final name when !name.startsWith(backupExcludedFolder))
          name,
  ]..sort();

  List<String> get backupFiles => [
    if (backups.existsSync())
      for (final entity in backups.listSync())
        if (entity is File && entity.path.endsWith('.zip'))
          entity.uri.pathSegments.last,
  ]..sort();

  Future<CreateBackupResult> createZip({
    BackupLimits limits = const BackupLimits(),
  }) => createBackup(
    CreateBackupRequest(
      root: notes.path,
      workFolder: work.path,
      target: zipPath,
      appVersion: '1.0.0',
      createdAt: DateTime(2026, 12, 28),
      limits: limits,
      quietPeriod: const Duration(milliseconds: 100),
    ),
    (_) {},
  );

  /// Writes a ZIP with any entries, as if made by someone else.
  File writeForeignZip(Map<String, List<int>> entries, {bool valid = true}) {
    final archive = Archive();
    if (valid) {
      final manifest = BackupManifest(
        appVersion: '1.0.0',
        createdAt: DateTime(2026, 12, 28),
        noteCount: 1,
      );
      archive.add(
        ArchiveFile.string(
          BackupManifest.entryName,
          jsonEncode(manifest.toJson()),
        ),
      );
    }
    entries.forEach(
      (name, bytes) => archive.add(ArchiveFile.bytes(name, bytes)),
    );
    return File(zipPath)..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
  }

  BackupSettings settings({
    BackupSchedule schedule = .daily,
    bool onlyOnWifi = true,
    int keep = 5,
  }) => .new(
    notesFolder: notes.path,
    schedule: schedule,
    onlyOnWifi: onlyOnWifi,
    keep: keep,
  );

  void delete() => root.deleteSync(recursive: true);
}

/// Keeps "uploaded" backups in memory.
class FakeRemoteStore implements RemoteBackupStore {
  new({this.isConfigured = true, String? account = 'user@example.com'})
    : account = ValueNotifier(account);

  @override
  final bool isConfigured;

  @override
  final ValueNotifier<String?> account;

  final backups = <RemoteBackup>[];
  final contents = <String, Uint8List>{};
  var _nextId = 0;

  /// Thrown by the next uploads.
  RemoteBackupException? uploadError;

  RemoteBackup add(String name, {required DateTime createdAt}) {
    final backup = RemoteBackup(
      id: '${_nextId++}',
      name: name,
      size: 1,
      createdAt: createdAt,
    );
    backups.add(backup);
    return backup;
  }

  @override
  Future<void> signIn() async => account.value = 'user@example.com';

  @override
  void cancelSignIn() {}

  @override
  Future<void> signOut() async => account.value = null;

  @override
  Future<RemoteBackup> upload(
    File zip, {
    void Function(double progress)? onProgress,
  }) async {
    if (uploadError case final error?) throw error;
    final bytes = zip.readAsBytesSync();
    final backup = RemoteBackup(
      id: '${_nextId++}',
      name: zip.uri.pathSegments.last,
      size: bytes.length,
      createdAt: BackupFileName.tryParse(zip.uri.pathSegments.last)!.createdAt,
    );
    backups.add(backup);
    contents[backup.id] = bytes;
    return backup;
  }

  @override
  Future<List<RemoteBackup>> list() async => [...backups.reversed];

  @override
  Future<void> download(
    RemoteBackup backup,
    File target, {
    void Function(double progress)? onProgress,
  }) async => target.writeAsBytesSync(contents[backup.id]!);

  @override
  Future<void> delete(RemoteBackup backup) async =>
      backups.removeWhere((other) => other.id == backup.id);
}
