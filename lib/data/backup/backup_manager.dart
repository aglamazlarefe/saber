import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_lock.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/backup_state.dart';
import 'package:saber/data/backup/remote_backup.dart';
import 'package:saber/data/backup/remote_backup_provider.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/version.dart';

/// The settings a backup needs. Prefs aren't available in the background,
/// so they are handed over when the background task is registered.
class BackupSettings {
  const new({
    required this.notesFolder,
    required this.schedule,
    required this.onlyOnWifi,
    required this.keep,
  });

  factory fromStows() => .new(
    notesFolder: FileManager.documentsDirectory,
    schedule: stows.backupSchedule.value,
    onlyOnWifi: stows.backupOnlyOnWifi.value,
    keep: stows.backupsToKeep.value,
  );

  static BackupSettings? tryParse(Map<String, dynamic>? data) {
    if (data case {
      'notesFolder': final String notesFolder,
      'schedule': final String schedule,
      'onlyOnWifi': final bool onlyOnWifi,
      'keep': final int keep,
    }) {
      return .new(
        notesFolder: notesFolder,
        schedule: BackupSchedule.values.asNameMap()[schedule] ?? .off,
        onlyOnWifi: onlyOnWifi,
        keep: keep,
      );
    }
    return null;
  }

  final String notesFolder;
  final BackupSchedule schedule;
  final bool onlyOnWifi;
  final int keep;

  Map<String, dynamic> toMap() => {
    'notesFolder': notesFolder,
    'schedule': schedule.name,
    'onlyOnWifi': onlyOnWifi,
    'keep': keep,
  };
}

/// A backup on this device.
class LocalBackup {
  const new({required this.file, required this.manifest, required this.size});

  final File file;
  final BackupManifest manifest;
  final int size;

  String get name => file.uri.pathSegments.last;
  DateTime get createdAt => manifest.createdAt.toLocal();
}

enum BackupPhase { preparing, copying, uploading, downloading, restoring }

/// [value] is null if it isn't known how long this takes.
typedef BackupProgress = ({BackupPhase phase, double? value});

enum BackupRunResult {
  created,
  createdIncomplete,

  /// Nothing has changed since the last complete backup.
  unchanged,

  /// Another backup or restore is running.
  busy,
  failed,
}

/// Makes and keeps backups.
///
/// They are in the app's private folder rather than in the notes folder, so
/// that they are neither listed as notes nor synced.
class BackupManager {
  new({
    this._folder,
    this._remote,
    this._isOnWifi = isOnWifi,
    this._now = DateTime.now,
    this.quietPeriod = const Duration(seconds: 2),
  });

  static final log = Logger('BackupManager');

  static final instance = BackupManager();

  Directory? _folder;
  final RemoteBackupStore? _remote;
  final Future<bool> Function() _isOnWifi;
  final DateTime Function() _now;
  final Duration quietPeriod;

  RemoteBackupStore get remote => _remote ?? remoteBackupStore;

  /// Null until [refresh] was called.
  final state = ValueNotifier<BackupState?>(null);

  /// Null while nothing is running (in this isolate).
  final progress = ValueNotifier<BackupProgress?>(null);

  /// The backups on this device, newest first. Null until [refresh] was called.
  final localBackups = ValueNotifier<List<LocalBackup>?>(null);

  Future<Directory> getFolder() async => _folder ??= Directory(
    '${(await getApplicationDocumentsDirectory()).path}/SaberBackups',
  );

  static Future<bool> isOnWifi() async {
    final connections = await Connectivity().checkConnectivity();
    return connections.contains(ConnectivityResult.wifi) ||
        connections.contains(ConnectivityResult.ethernet);
  }

  Future<File> _stateFile() async =>
      File('${(await getFolder()).path}/state.json');

  Future<BackupState?> _readState() async => .read(await _stateFile());

  Future<void> _writeState(BackupState newState) async {
    newState.write(await _stateFile());
    state.value = newState;
  }

  /// Reads what other isolates may have changed.
  Future<void> refresh() async {
    state.value = await _readState();
    localBackups.value = await _listLocal();
  }

  Future<List<LocalBackup>> _listLocal() async {
    final folder = await getFolder();
    if (!folder.existsSync()) return [];
    final paths = [
      await for (final entity in folder.list(followLinks: false))
        if (entity is File &&
            BackupFileName.tryParse(entity.uri.pathSegments.last) != null)
          entity.path,
    ];
    if (paths.isEmpty) return [];
    final manifests = await runInIsolate(_readManifests, paths);
    return [
      for (final path in paths)
        if (manifests[path] case final manifest?)
          LocalBackup(
            file: File(path),
            manifest: manifest,
            size: File(path).lengthSync(),
          ),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Runs [action] unless a backup or restore is already running, in which
  /// case it returns null. [action] gets an empty folder for temporary files.
  Future<T?> exclusively<T>(
    Future<T> Function(Directory workFolder, BackupLock lock) action,
  ) async {
    if (progress.value != null) return null;
    progress.value = (phase: .preparing, value: null);
    BackupLock? lock;
    Directory? workFolder;
    try {
      final folder = await getFolder();
      lock = await BackupLock.tryAcquire(File('${folder.path}/lock'));
      if (lock == null) return null;
      workFolder = Directory('${folder.path}/work');
      // Left behind if the app was killed
      if (workFolder.existsSync()) await workFolder.delete(recursive: true);
      await workFolder.create(recursive: true);
      return await action(workFolder, lock);
    } finally {
      if (lock != null && lock.isHeld && workFolder != null) {
        try {
          await workFolder.delete(recursive: true);
        } on FileSystemException catch (e, st) {
          log.warning('Failed to delete temporary files', e, st);
        }
      }
      lock?.release();
      progress.value = null;
    }
  }

  /// Makes a backup unless nothing has changed, then uploads it if possible.
  ///
  /// How it went is also stored in [state].
  Future<BackupRunResult> backUp(BackupSettings settings) async {
    try {
      final result = await exclusively((workFolder, lock) async {
        final result = await _create(settings, workFolder, lock);
        if (result != .failed) await _upload(settings);
        return result;
      });
      return result ?? .busy;
    } catch (e, st) {
      log.severe('Backup failed: $e', e, st);
      return .failed;
    } finally {
      await _tryRefresh();
    }
  }

  Future<void> _tryRefresh() async {
    try {
      await refresh();
    } catch (e, st) {
      log.warning('Failed to list the backups', e, st);
    }
  }

  Future<BackupRunResult> _create(
    BackupSettings settings,
    Directory workFolder,
    BackupLock lock,
  ) async {
    final startedAt = _now();
    final state = await _readState() ?? BackupState.fresh();
    try {
      final current = await runInIsolate(
        _fingerprintNotes,
        settings.notesFolder,
      );
      // An empty backup is useless, but could replace a good one
      if (current.noteCount == 0) throw const BackupException(.noNotes);
      if (current.fingerprint == state.fingerprint && await _hasFile(state)) {
        return .unchanged;
      }

      progress.value = (phase: .copying, value: 0);
      final target = '${workFolder.path}/backup.zip';
      final result = await runInIsolate(
        createBackup,
        CreateBackupRequest(
          root: settings.notesFolder,
          workFolder: workFolder.path,
          target: target,
          appVersion: buildName,
          createdAt: startedAt,
          quietPeriod: quietPeriod,
        ),
        onProgress: (value) => progress.value = (phase: .copying, value: value),
      );
      if (result.noteCount == 0) throw const BackupException(.noNotes);
      if (!lock.isHeld) throw const BackupException(.busy);

      final file = await _moveIntoPlace(
        File(target),
        createdAt: startedAt,
        tag: state.tag,
        isComplete: result.isComplete,
      );
      await _writeState(
        state.withAttempt(
          at: startedAt,
          outcome: result.isComplete ? .complete : .incomplete,
          failedNotes: result.failedNotes,
          noteCount: result.noteCount,
          newFile: file.uri.pathSegments.last,
          fingerprint: result.fingerprint,
        ),
      );
      await _pruneLocal(settings.keep, created: file);
      return result.isComplete ? .created : .createdIncomplete;
    } catch (e, st) {
      log.severe('Failed to make a backup: $e', e, st);
      await _writeState(
        state.withAttempt(
          at: startedAt,
          outcome: .failed,
          error: errorKindOf(e),
        ),
      );
      return .failed;
    }
  }

  static BackupErrorKind errorKindOf(Object error) {
    if (error is BackupException) return error.kind;
    if (isOutOfSpace(error)) return .noSpace;
    return .other;
  }

  Future<bool> _hasFile(BackupState state) async {
    final name = state.fileName;
    if (name == null) return false;
    return (await _listLocal()).any((backup) => backup.name == name);
  }

  Future<File> _moveIntoPlace(
    File file, {
    required DateTime createdAt,
    required String tag,
    required bool isComplete,
  }) async {
    final folder = await getFolder();
    var date = createdAt;
    while (true) {
      final name = BackupFileName(
        createdAt: date,
        tag: tag,
        isComplete: isComplete,
      );
      final target = File('${folder.path}/$name');
      if (!target.existsSync()) return file.renameSync(target.path);
      date = date.add(const Duration(seconds: 1));
    }
  }

  /// Deletes old backups. Only called once [created] has been verified.
  Future<void> _pruneLocal(int keep, {required File created}) async {
    try {
      final backups = await _listLocal();
      final index = backups.indexWhere(
        (backup) => backup.name == created.uri.pathSegments.last,
      );
      if (index == -1) {
        log.severe('The new backup is missing, so old ones are kept');
        return;
      }
      final outdated = backupsToDelete(
        [backups.removeAt(index), ...backups],
        keep: keep,
        isComplete: (backup) => backup.manifest.isComplete,
      );
      for (final backup in outdated) {
        await backup.file.delete();
      }
    } on FileSystemException catch (e, st) {
      log.warning('Failed to delete old backups', e, st);
    }
  }

  /// Deletes a backup at the user's request.
  Future<void> deleteLocal(LocalBackup backup) async {
    await backup.file.delete();
    await _tryRefresh();
  }

  /// Uploads the last backup if that hasn't been done yet, or in any case if
  /// [again] is true, e.g. for another account.
  /// Returns false if something else is running.
  Future<bool> uploadPending(
    BackupSettings settings, {
    bool again = false,
  }) async {
    final done = await exclusively((_, _) async {
      if (again) {
        final state = await _readState();
        final newest = (await _listLocal()).firstOrNull;
        if (state != null && newest != null) {
          await _writeState(state.withPendingUpload(newest.name));
        }
      }
      await _upload(settings);
      return true;
    });
    return done ?? false;
  }

  /// Never throws for a failed upload, as the local backup is fine.
  Future<void> _upload(BackupSettings settings) async {
    final state = await _readState();
    final name = state?.pendingUpload;
    final remote = this.remote;
    if (state == null || name == null) return;
    if (!remote.isConfigured || !await _isSignedIn(remote)) return;

    final file = File('${(await getFolder()).path}/$name');
    if (!file.existsSync()) {
      return _writeState(state.withUpload(at: _now(), isDone: true));
    }

    final RemoteBackup uploaded;
    try {
      // Tried again later
      if (settings.onlyOnWifi && !await _isOnWifi()) return;
      progress.value = (phase: .uploading, value: null);
      uploaded = await remote.upload(
        file,
        onProgress: (value) =>
            progress.value = (phase: .uploading, value: value),
      );
      if (uploaded.size != file.lengthSync()) {
        throw const RemoteBackupException(.corrupted, 'Wrong size');
      }
    } catch (e, st) {
      log.warning('Failed to upload the backup: $e', e, st);
      return _writeState(
        state.withUpload(at: _now(), error: remoteErrorKindOf(e)),
      );
    }
    await _writeState(state.withUpload(at: _now(), isDone: true));
    await _pruneRemote(remote, uploaded, tag: state.tag, keep: settings.keep);
  }

  static RemoteBackupErrorKind remoteErrorKindOf(Object error) =>
      switch (error) {
        RemoteBackupException(:final kind) => kind,
        SocketException() || TimeoutException() => .network,
        _ => .other,
      };

  /// The account may still be loading, e.g. right after the app has started.
  static Future<bool> _isSignedIn(RemoteBackupStore remote) async {
    if (remote.account.value != null) return true;
    final changed = Completer<void>();
    void onChanged() {
      if (!changed.isCompleted) changed.complete();
    }

    remote.account.addListener(onChanged);
    try {
      await changed.future.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // Not signed in
    } finally {
      remote.account.removeListener(onChanged);
    }
    return remote.account.value != null;
  }

  /// Deletes old backups of this installation, but not those of others:
  /// after a reinstall, they could be the only ones with all notes.
  Future<void> _pruneRemote(
    RemoteBackupStore remote,
    RemoteBackup uploaded, {
    required String tag,
    required int keep,
  }) async {
    try {
      final backups = [
        for (final backup in await remote.list())
          if (BackupFileName.tryParse(backup.name)?.tag == tag) backup,
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final index = backups.indexWhere((backup) => backup.id == uploaded.id);
      if (index == -1) {
        log.severe('The uploaded backup is not listed, so old ones are kept');
        return;
      }
      final outdated = backupsToDelete(
        [backups.removeAt(index), ...backups],
        keep: keep,
        isComplete: (backup) =>
            BackupFileName.tryParse(backup.name)!.isComplete,
      );
      for (final backup in outdated) {
        await remote.delete(backup);
      }
    } catch (e, st) {
      log.warning('Failed to delete old remote backups', e, st);
    }
  }

  /// A folder for a downloaded or picked backup, emptied each time.
  static Future<Directory> prepareImportFolder() async {
    final folder = await _importFolder();
    if (folder.existsSync()) await folder.delete(recursive: true);
    return folder.create(recursive: true);
  }

  static Future<void> clearImportFolder() async {
    try {
      final folder = await _importFolder();
      if (folder.existsSync()) await folder.delete(recursive: true);
    } on FileSystemException catch (e, st) {
      log.warning('Failed to delete the imported backup', e, st);
    }
  }

  static Future<Directory> _importFolder() async =>
      Directory('${(await getTemporaryDirectory()).path}/saber_backup_import');

  /// Downloads a remote backup to a temporary file.
  /// Returns null if a backup or restore is running.
  Future<File?> download(RemoteBackup backup) => exclusively((_, _) async {
    final folder = await prepareImportFolder();
    final file = File('${folder.path}/backup.zip');
    progress.value = (phase: .downloading, value: null);
    await remote.download(
      backup,
      file,
      onProgress: (value) =>
          progress.value = (phase: .downloading, value: value),
    );
    if (file.lengthSync() != backup.size) {
      throw const RemoteBackupException(.corrupted, 'Wrong size');
    }
    return file;
  });

  /// Lists the notes in a backup.
  /// Throws a [BackupException] if it's not an intact backup.
  static Future<BackupContents> readContents(File zip) =>
      runInIsolate(_readContents, zip.path);

  DateTime? _lastCheck;

  /// Makes a backup if one is due, or uploads one that is still waiting.
  ///
  /// Called often, so it returns early if it has just been called.
  Future<void> runIfDue(BackupSettings settings) async {
    final now = _now();
    final lastCheck = _lastCheck;
    if (lastCheck != null &&
        now.difference(lastCheck).abs() < const Duration(minutes: 15)) {
      return;
    }
    if (progress.value != null) return;

    final state = await _readState();
    final isDue = isBackupDue(
      schedule: settings.schedule,
      lastBackup: state?.lastComplete,
      lastFailure: state?.lastFailure,
      now: now,
      // Checked by backUp, since it means looking at every note
      changedSinceLastBackup: true,
    );
    if (isDue) {
      final result = await backUp(settings);
      if (result != .busy) _lastCheck = now;
    } else if (remote.isConfigured && state?.pendingUpload != null) {
      if (await uploadPending(settings)) _lastCheck = now;
    }
  }

  /// Forgets when [runIfDue] was last called, e.g. as the settings changed.
  void resetCheck() => _lastCheck = null;

  @visibleForTesting
  Future<BackupState?> readStateForTest() => _readState();
}

/// Whether heavy work is done in another isolate. Widget tests can't wait for
/// other isolates.
@visibleForTesting
var debugRunBackupsInIsolate = true;

/// Runs [task] in another isolate, unless this is turned off in a test.
Future<T> runInIsolate<T, A>(
  FutureOr<T> Function(A argument, void Function(double) onProgress) task,
  A argument, {
  void Function(double progress)? onProgress,
}) async {
  if (!debugRunBackupsInIsolate) {
    return await task(argument, onProgress ?? (_) {});
  }
  final port = ReceivePort();
  final subscription = port.listen((message) {
    onProgress?.call(message as double);
  });
  try {
    return await _spawn(task, argument, port.sendPort);
  } finally {
    await subscription.cancel();
    port.close();
  }
}

/// Separate from [runInIsolate], so that the closure which is sent to the
/// isolate doesn't capture anything else.
Future<T> _spawn<T, A>(
  FutureOr<T> Function(A argument, void Function(double) onProgress) task,
  A argument,
  SendPort port,
) => Isolate.run(() => task(argument, port.send));

BackupContents _readContents(String path, void Function(double) _) =>
    readBackup(path);

Map<String, BackupManifest> _readManifests(
  List<String> paths,
  void Function(double) _,
) => readManifests(paths);

({String fingerprint, int noteCount}) _fingerprintNotes(
  String root,
  void Function(double) _,
) => fingerprintNotes(root);
