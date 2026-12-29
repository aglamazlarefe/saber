/// Pure rules for backups: schedule, retention, names and limits.
/// Kept free of I/O and Flutter so they are easy to test.
library;

import 'package:saber/data/flashcards/flashcard_files.dart';

enum BackupSchedule {
  off,
  daily,
  weekly;

  Duration? get interval => switch (this) {
    .off => null,
    .daily => const Duration(days: 1),
    .weekly => const Duration(days: 7),
  };
}

/// How long to wait after a failed or incomplete backup before the next
/// automatic attempt.
const backupRetryDelay = Duration(hours: 4);

/// Whether an automatic backup should run now.
///
/// [lastBackup] is the last complete backup, [lastFailure] the last attempt
/// if that one wasn't complete.
bool isBackupDue({
  required BackupSchedule schedule,
  required DateTime? lastBackup,
  required DateTime now,
  required bool changedSinceLastBackup,
  DateTime? lastFailure,
}) {
  final interval = schedule.interval;
  if (interval == null) return false;
  if (!changedSinceLastBackup) return false;
  if (lastFailure != null && !_hasPassed(backupRetryDelay, lastFailure, now)) {
    return false;
  }
  if (lastBackup == null) return true;
  return _hasPassed(interval, lastBackup, now);
}

/// Dates in the future come from a clock that was wrong, so they never
/// postpone anything.
bool _hasPassed(Duration duration, DateTime since, DateTime now) =>
    since.isAfter(now) || now.difference(since) >= duration;

/// Returns the backups that retention should delete.
///
/// [newestFirst] must start with the backup that was just made, which is never
/// deleted. The newest [keep] are kept (at least one). Incomplete backups are
/// counted separately, so they can never push out a complete one.
List<T> backupsToDelete<T>(
  List<T> newestFirst, {
  required int keep,
  required bool Function(T backup) isComplete,
}) {
  final keepCount = keep < 1 ? 1 : keep;
  return [
    ...newestFirst.where(isComplete).skip(keepCount),
    ...newestFirst.where((backup) => !isComplete(backup)).skip(keepCount),
  ];
}

/// Limits which are checked while unpacking, against zip bombs.
/// Backups are never made larger than this, so each one can be restored.
class BackupLimits {
  const new({
    this.maxEntryBytes = 2 * _gibibyte,
    this.maxTotalBytes = 16 * _gibibyte,
    this.maxEntries = 500000,
  });

  static const _gibibyte = 1024 * 1024 * 1024;

  final int maxEntryBytes;
  final int maxTotalBytes;
  final int maxEntries;
}

/// The name of a backup file, e.g. `saber-backup-20261228-140533-k3f9.zip`.
///
/// The tag tells apart the backups of different devices and installations
/// which share a remote account, so that they never delete each other's.
class BackupFileName {
  const new({
    required this.createdAt,
    required this.tag,
    required this.isComplete,
  });

  final DateTime createdAt;
  final String tag;
  final bool isComplete;

  static final _regex = RegExp(
    r'^saber-backup-(\d{4})(\d\d)(\d\d)-(\d\d)(\d\d)(\d\d)-([a-z0-9]{4,16})'
    r'(-incomplete)?\.zip$',
  );

  /// Returns null if [name] wasn't made by the app.
  static BackupFileName? tryParse(String name) {
    final match = _regex.firstMatch(name);
    if (match == null) return null;
    int number(int group) => int.parse(match[group]!);
    return BackupFileName(
      createdAt: DateTime(
        number(1),
        number(2),
        number(3),
        number(4),
        number(5),
        number(6),
      ),
      tag: match[7]!,
      isComplete: match[8] == null,
    );
  }

  @override
  String toString() {
    String pad(int number, [int width = 2]) => '$number'.padLeft(width, '0');
    final date =
        '${pad(createdAt.year, 4)}${pad(createdAt.month)}${pad(createdAt.day)}'
        '-${pad(createdAt.hour)}${pad(createdAt.minute)}'
        '${pad(createdAt.second)}';
    return 'saber-backup-$date-$tag${isComplete ? '' : '-incomplete'}.zip';
  }
}

/// The hidden folder of `TrashManager`, which only exists in the root folder.
const backupExcludedFolder = '.saber_trash';

/// Returns why [entryName] is dangerous to unpack, or null if it's safe.
/// Rejects anything that could end up outside of the notes folder (zip slip)
/// or in the trash.
String? unsafeEntryReason(String entryName) {
  if (entryName.isEmpty) return 'empty name';
  if (entryName.contains('\\')) return 'backslash in name';
  if (entryName.contains(RegExp(r'[\x00-\x1F]'))) return 'control character';
  if (entryName.startsWith('/')) return 'absolute path';
  if (RegExp('^[A-Za-z]:').hasMatch(entryName)) return 'drive letter';
  final segments = entryName.split('/');
  for (final segment in segments) {
    if (segment.isEmpty) return 'empty path segment';
    // Windows ignores trailing dots and spaces
    if (RegExp(r'^\.[. ]*$').hasMatch(segment)) return 'relative segment';
  }
  final root = segments.first.trim().replaceFirst(RegExp(r'[. ]+$'), '');
  if (root.toLowerCase() == backupExcludedFolder) return 'inside the trash';
  return null;
}

final _noteFileRegex = RegExp(r'^(.*\.sbn2?)(?:\.(\d+))?$', dotAll: true);

/// Splits the name or path of a note's file into its main file and its asset
/// number (null for the main file). Returns null for anything else,
/// including previews, and for files in the folder with the flashcards.
({String main, int? asset})? parseNoteFile(String path) {
  if (isInFlashcardsFolder(path)) return null;
  final match = _noteFileRegex.firstMatch(path);
  if (match == null) return null;
  final digits = match[2];
  if (digits == null) return (main: path, asset: null);
  final asset = int.tryParse(digits);
  // e.g. "01", which the app never writes
  if (asset == null || '$asset' != digits) return null;
  return (main: match[1]!, asset: asset);
}

/// The manifest stored in every backup.
class BackupManifest {
  const new({
    required this.appVersion,
    required this.createdAt,
    required this.noteCount,
    this.formatVersion = currentFormatVersion,
    this.failedNotes = const [],
  });

  static const entryName = 'saber-backup.json';
  static const currentFormatVersion = 1;
  static const _app = 'saber';

  final int formatVersion;
  final String appVersion;
  final DateTime createdAt;
  final int noteCount;

  /// Notes which exist but couldn't be backed up.
  final List<String> failedNotes;

  bool get isComplete => failedNotes.isEmpty;

  Map<String, Object?> toJson() => {
    'app': _app,
    'formatVersion': formatVersion,
    'appVersion': appVersion,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'noteCount': noteCount,
    'failedNotes': failedNotes,
  };

  /// Throws [FormatException] if this isn't a manifest, and
  /// [NewerBackupException] if it was made by a newer version of the app.
  factory fromJson(Object? json) {
    if (json case {'app': _app, 'formatVersion': final int formatVersion}
        when formatVersion > currentFormatVersion) {
      throw const NewerBackupException();
    }
    if (json
        case {
          'app': _app,
          'formatVersion': final int formatVersion,
          'appVersion': final String appVersion,
          'createdAt': final String createdAt,
          'noteCount': final int noteCount,
          'failedNotes': final List<Object?> failedNotes,
        }
        when noteCount >= 0) {
      return .new(
        formatVersion: formatVersion,
        appVersion: appVersion,
        createdAt: DateTime.parse(createdAt),
        noteCount: noteCount,
        failedNotes: failedNotes.whereType<String>().toList(),
      );
    }
    throw const FormatException('Invalid backup manifest');
  }
}

class const NewerBackupException() implements Exception;

/// Decides the message shown when a backup or restore fails.
enum BackupErrorKind {
  busy,
  noNotes,
  folderUnavailable,
  noSpace,
  verificationFailed,
  notABackup,
  damaged,
  unsafe,
  tooLarge,
  newerVersion,
  other,
}

class BackupException implements Exception {
  const new(this.kind, [this.message]);

  final BackupErrorKind kind;

  /// Details for the log, not for the user.
  final String? message;

  @override
  String toString() =>
      'BackupException(${kind.name}${message == null ? '' : ': $message'})';
}
