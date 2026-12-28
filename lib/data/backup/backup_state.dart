import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:logging/logging.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/backup/remote_backup.dart';

enum BackupOutcome { complete, incomplete, failed }

/// What is known about earlier backups.
///
/// Kept in a file instead of a pref, since prefs can't be shared with the
/// isolate that makes backups in the background.
class BackupState {
  const new({
    required this.tag,
    this.lastAttempt,
    this.lastOutcome,
    this.lastError,
    this.failedNotes = const [],
    this.noteCount = 0,
    this.lastComplete,
    this.fileName,
    this.fingerprint,
    this.pendingUpload,
    this.lastUpload,
    this.uploadError,
  });

  factory fresh() {
    const characters = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return .new(
      tag: List.generate(
        8,
        (_) => characters[random.nextInt(characters.length)],
      ).join(),
    );
  }

  static final log = Logger('BackupState');

  /// Identifies this installation in the names of its backups.
  final String tag;

  final DateTime? lastAttempt;
  final BackupOutcome? lastOutcome;
  final BackupErrorKind? lastError;
  final List<String> failedNotes;
  final int noteCount;

  /// When the last complete backup was made.
  final DateTime? lastComplete;

  /// The last complete backup, and the state of the notes at that time.
  final String? fileName;
  final String? fingerprint;

  /// The backup which should be uploaded next.
  final String? pendingUpload;
  final DateTime? lastUpload;
  final RemoteBackupErrorKind? uploadError;

  /// When the last attempt was made, if it wasn't complete.
  DateTime? get lastFailure =>
      lastOutcome == null || lastOutcome == .complete ? null : lastAttempt;

  BackupState withAttempt({
    required DateTime at,
    required BackupOutcome outcome,
    BackupErrorKind? error,
    List<String> failedNotes = const [],
    int? noteCount,
    String? newFile,
    String? fingerprint,
  }) => .new(
    tag: tag,
    lastAttempt: at,
    lastOutcome: outcome,
    lastError: error,
    failedNotes: failedNotes,
    noteCount: noteCount ?? this.noteCount,
    lastComplete: outcome == .complete ? at : lastComplete,
    fileName: outcome == .complete ? newFile : fileName,
    fingerprint: outcome == .complete ? fingerprint : this.fingerprint,
    pendingUpload: newFile ?? pendingUpload,
    lastUpload: lastUpload,
    uploadError: newFile == null ? uploadError : null,
  );

  BackupState withUpload({
    required DateTime at,
    RemoteBackupErrorKind? error,
    bool isDone = false,
  }) => .new(
    tag: tag,
    lastAttempt: lastAttempt,
    lastOutcome: lastOutcome,
    lastError: lastError,
    failedNotes: failedNotes,
    noteCount: noteCount,
    lastComplete: lastComplete,
    fileName: fileName,
    fingerprint: fingerprint,
    pendingUpload: isDone ? null : pendingUpload,
    lastUpload: isDone && error == null ? at : lastUpload,
    uploadError: error,
  );

  BackupState withPendingUpload(String name) => .new(
    tag: tag,
    lastAttempt: lastAttempt,
    lastOutcome: lastOutcome,
    lastError: lastError,
    failedNotes: failedNotes,
    noteCount: noteCount,
    lastComplete: lastComplete,
    fileName: fileName,
    fingerprint: fingerprint,
    pendingUpload: name,
    lastUpload: lastUpload,
  );

  Map<String, Object?> toJson() => {
    'tag': tag,
    'lastAttempt': lastAttempt?.toUtc().toIso8601String(),
    'lastOutcome': lastOutcome?.name,
    'lastError': lastError?.name,
    'failedNotes': failedNotes,
    'noteCount': noteCount,
    'lastComplete': lastComplete?.toUtc().toIso8601String(),
    'fileName': fileName,
    'fingerprint': fingerprint,
    'pendingUpload': pendingUpload,
    'lastUpload': lastUpload?.toUtc().toIso8601String(),
    'uploadError': uploadError?.name,
  };

  factory fromJson(Map<String, Object?> json) {
    DateTime? date(String key) =>
        DateTime.tryParse(json[key] as String? ?? '')?.toLocal();
    return .new(
      tag: json['tag'] as String,
      lastAttempt: date('lastAttempt'),
      lastOutcome: BackupOutcome.values.asNameMap()[json['lastOutcome']],
      lastError: BackupErrorKind.values.asNameMap()[json['lastError']],
      failedNotes: List<String>.from(json['failedNotes'] as List? ?? const []),
      noteCount: json['noteCount'] as int? ?? 0,
      lastComplete: date('lastComplete'),
      fileName: json['fileName'] as String?,
      fingerprint: json['fingerprint'] as String?,
      pendingUpload: json['pendingUpload'] as String?,
      lastUpload: date('lastUpload'),
      uploadError: RemoteBackupErrorKind.values
          .asNameMap()[json['uploadError']],
    );
  }

  static BackupState? read(File file) {
    if (!file.existsSync()) return null;
    try {
      final json = jsonDecode(file.readAsStringSync());
      return .fromJson(json as Map<String, Object?>);
    } catch (e, st) {
      log.warning('Failed to read the backup state', e, st);
      return null;
    }
  }

  void write(File file) {
    File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode(toJson()), flush: true)
      ..renameSync(file.path);
  }
}
