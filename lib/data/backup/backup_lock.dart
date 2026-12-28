import 'dart:async';
import 'dart:io';
import 'dart:math';

/// A lock file, so that only one backup or restore runs at a time, including
/// in other isolates (file locks of the OS only work between processes).
///
/// The holder touches the file regularly. If the app was killed, that stops,
/// and the lock can be taken over.
class BackupLock {
  new _(this._file, this._token, Duration heartbeat) {
    _timer = Timer.periodic(heartbeat, (_) => _touch());
  }

  final File _file;
  final String _token;
  late final Timer _timer;

  /// Returns null if a backup or restore is already running.
  static Future<BackupLock?> tryAcquire(
    File file, {
    Duration heartbeat = const Duration(seconds: 15),
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    final random = Random.secure();
    final token = List.generate(4, (_) => random.nextInt(1 << 32)).join('-');
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        file.createSync(recursive: true, exclusive: true);
        file.writeAsStringSync(token, flush: true);
        return BackupLock._(file, token, heartbeat);
      } on PathExistsException {
        if (!await _isStale(file, heartbeat, staleAfter)) return null;
        // Only one isolate can win this rename
        final stale = '${file.path}.$token';
        try {
          file.renameSync(stale);
          File(stale).deleteSync();
        } on FileSystemException {
          return null;
        }
      }
    }
    return null;
  }

  static Future<bool> _isStale(
    File file,
    Duration heartbeat,
    Duration staleAfter,
  ) async {
    final before = FileStat.statSync(file.path);
    if (before.type == FileSystemEntityType.notFound) return false;
    if (DateTime.now().difference(before.modified).abs() < staleAfter) {
      return false;
    }
    // The device may have been asleep, so give the holder time to wake up
    await Future<void>.delayed(heartbeat * 1.5);
    return FileStat.statSync(file.path).modified == before.modified;
  }

  /// Whether this is still the holder. False if another isolate took over.
  bool get isHeld {
    try {
      return _file.readAsStringSync() == _token;
    } on FileSystemException {
      return false;
    }
  }

  void _touch() {
    if (!isHeld) return _timer.cancel();
    try {
      _file.setLastModifiedSync(DateTime.now());
    } on FileSystemException {
      // Tried again at the next heartbeat
    }
  }

  void release() {
    _timer.cancel();
    if (!isHeld) return;
    try {
      _file.deleteSync();
    } on FileSystemException {
      // It becomes stale instead
    }
  }
}
