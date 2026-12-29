import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/remote_backup.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/i18n/strings.g.dart';

String backupErrorMessage(BackupErrorKind kind) => switch (kind) {
  .busy => t.backup.errors.busy,
  .noNotes => t.backup.errors.noNotes,
  .folderUnavailable => t.backup.errors.folderUnavailable,
  .noSpace => t.backup.errors.noSpace,
  .verificationFailed => t.backup.errors.verificationFailed,
  .notABackup => t.backup.errors.notABackup,
  .damaged => t.backup.errors.damaged,
  .unsafe => t.backup.errors.unsafe,
  .tooLarge => t.backup.errors.tooLarge,
  .newerVersion => t.backup.errors.newerVersion,
  .other => t.backup.errors.other,
};

String remoteErrorMessage(RemoteBackupErrorKind kind) => switch (kind) {
  .signInNeeded => t.backup.driveErrors.signInNeeded,
  .cancelled => t.backup.driveErrors.cancelled,
  .network => t.backup.driveErrors.network,
  .quotaExceeded => t.backup.driveErrors.quotaExceeded,
  .corrupted => t.backup.driveErrors.corrupted,
  .other => t.backup.driveErrors.other,
};

String errorMessageOf(Object error) => error is RemoteBackupException
    ? remoteErrorMessage(error.kind)
    : backupErrorMessage(BackupManager.errorKindOf(error));

String backupPhaseMessage(BackupPhase phase) => switch (phase) {
  .preparing => t.backup.phases.preparing,
  .copying => t.backup.phases.copying,
  .uploading => t.backup.phases.uploading,
  .downloading => t.backup.phases.downloading,
  .restoring => t.backup.phases.restoring,
};

String formatBackupDate(BuildContext context, DateTime date) {
  final localizations = MaterialLocalizations.of(context);
  final local = date.toLocal();
  final time = localizations.formatTimeOfDay(
    .fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${localizations.formatShortDate(local)}, $time';
}

String formatBackupSize(int bytes) {
  const kibibyte = 1024;
  const mebibyte = 1024 * kibibyte;
  if (bytes < mebibyte) return '${(bytes / kibibyte).ceil()} KB';
  return '${(bytes / mebibyte).toStringAsFixed(1)} MB';
}

/// The first few of [names], so that the message stays short.
String summariseNames(List<String> names, {int max = 8}) => [
  for (final name in names.take(max))
    if (isInFlashcardsFolder(name)) '• ${t.flashcards.title}' else '• $name',
  if (names.length > max) t.backup.status.andMore(n: names.length - max),
].join('\n');

Future<void> showBackupMessage(BuildContext context, String message) =>
    showDialog(
      context: context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(t.backup.title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.backup.ok),
          ),
        ],
      ),
    );

/// Shows what [manager] is doing, or nothing if it's idle.
class const BackupProgressView({
  super.key,
  required final BackupManager manager,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: manager.progress,
    builder: (context, progress, _) {
      if (progress == null) return const SizedBox.shrink();
      return Padding(
        padding: const .symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 8,
          children: [
            Text(backupPhaseMessage(progress.phase)),
            LinearProgressIndicator(value: progress.value),
          ],
        ),
      );
    },
  );
}
