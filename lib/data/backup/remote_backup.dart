import 'dart:io';

import 'package:flutter/foundation.dart';

/// A place outside the device where backups are kept.
abstract interface class RemoteBackupStore {
  /// Whether this build has what it needs, e.g. a client id.
  bool get isConfigured;

  /// The signed-in account, or null. Notifies the UI of changes.
  ValueListenable<String?> get account;

  Future<void> signIn();
  void cancelSignIn();
  Future<void> signOut();

  /// Uploads [zip] and returns once the stored copy has been verified.
  Future<RemoteBackup> upload(
    File zip, {
    void Function(double progress)? onProgress,
  });

  /// Newest first; only backups created by this app.
  Future<List<RemoteBackup>> list();

  Future<void> download(
    RemoteBackup backup,
    File target, {
    void Function(double progress)? onProgress,
  });

  Future<void> delete(RemoteBackup backup);
}

class RemoteBackup {
  const new({
    required this.id,
    required this.name,
    required this.size,
    required this.createdAt,
  });

  final String id;
  final String name;
  final int size;
  final DateTime createdAt;
}

/// Thrown by [RemoteBackupStore]; [kind] decides the message shown.
class RemoteBackupException implements Exception {
  const new(this.kind, [this.message]);

  final RemoteBackupErrorKind kind;

  /// Details for the log, not for the user.
  final String? message;

  @override
  String toString() =>
      'RemoteBackupException(${kind.name}${message == null ? '' : ': $message'})';
}

enum RemoteBackupErrorKind {
  signInNeeded,
  cancelled,
  network,
  quotaExceeded,
  corrupted,
  other,
}
