import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:workmanager/workmanager.dart';

/// Makes backups on time: in the background if the system allows it, and
/// otherwise when the app is started or resumed.
class BackupScheduler {
  // disable constructor
  new _();

  static final log = Logger('BackupScheduler');

  /// The name of the background task.
  static const taskName = 'background-backup';

  // Lives as long as the app
  static AppLifecycleListener? _lifecycleListener;
  static Function? _backgroundDispatcher;

  /// Call this once the app is running. [backgroundDispatcher] is run by the
  /// system for all background tasks; it must call [runInBackground].
  static Future<void> start(Function backgroundDispatcher) async {
    if (_lifecycleListener != null) return;
    _backgroundDispatcher = backgroundDispatcher;
    _lifecycleListener = AppLifecycleListener(onResume: _check);

    final prefs = [
      stows.backupSchedule,
      stows.backupOnlyOnWifi,
      stows.backupsToKeep,
    ];
    await Future.wait(prefs.map((pref) => pref.waitUntilRead()));

    // Let the app start first
    await Future<void>.delayed(const Duration(seconds: 5));
    for (final pref in prefs) {
      pref.addListener(_onSettingsChanged);
    }
    stows.customDataDir.addListener(_onNotesFolderChanged);
    await _registerTask();
    _check();
  }

  static void _onSettingsChanged() {
    BackupManager.instance.resetCheck();
    unawaited(_registerTask());
    _check();
  }

  static void _onNotesFolderChanged() async {
    // FileManager listens to the same pref and has to move the notes first
    await Future<void>.delayed(const Duration(seconds: 5));
    await _registerTask();
  }

  static void _check() {
    if (!stows.backupSchedule.loaded) return;
    unawaited(
      BackupManager.instance
          .runIfDue(.fromStows())
          .catchError(
            (Object e, StackTrace st) =>
                log.severe('Failed to check for a due backup: $e', e, st),
          ),
    );
  }

  static Future<void> _registerTask() async {
    if (!Platform.isAndroid) return;
    try {
      final settings = BackupSettings.fromStows();
      if (settings.schedule == .off) {
        return await Workmanager().cancelByUniqueName(taskName);
      }
      await Workmanager().initialize(_backgroundDispatcher!);
      const frequency = Duration(hours: 12);
      await Workmanager().registerPeriodicTask(
        taskName,
        taskName,
        frequency: frequency,
        initialDelay: frequency,
        inputData: settings.toMap(),
        // Keeps the time of the next run
        existingWorkPolicy: .update,
        constraints: Constraints(
          requiresBatteryNotLow: true,
          requiresStorageNotLow: true,
        ),
      );
    } catch (e, st) {
      log.severe('Failed to schedule backups: $e', e, st);
    }
  }

  /// Runs the background task. Prefs can't be read there, so everything it
  /// needs is in [inputData].
  static Future<bool> runInBackground(Map<String, dynamic>? inputData) async {
    try {
      final settings = BackupSettings.tryParse(inputData);
      if (settings != null) await BackupManager.instance.runIfDue(settings);
    } catch (e, st) {
      log.severe('Background backup failed: $e', e, st);
    }
    // There's no need for the system to retry, as this runs regularly
    return true;
  }
}
