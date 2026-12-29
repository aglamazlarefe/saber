import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/storage/storage_files.dart';

/// Replaces files so that they always have either their old or their new
/// contents, even if the app is killed or the disk is full in between.
///
/// Also knows which files are being written, as those can't be seen on disk
/// until they are complete.
class FileReplacer {
  // disable constructor
  new _();

  static final log = Logger('FileReplacer');

  /// The end of the names of temporary files.
  static const tempSuffix = '.saber_saving.tmp';

  /// Different in each isolate, so that two never use the same name.
  static final _session = Random().nextInt(1 << 32).toRadixString(36);
  static var _tempCounter = 0;

  /// The last requested write of each path that isn't finished.
  static final _writes = <String, Future<void>>{};

  static String _key(String path) => path.replaceAll('\\', '/');

  /// Called before a file is replaced, so tests can simulate failures.
  @visibleForTesting
  static Future<void> Function(File temp, File target)? debugBeforeRename;

  /// Whether a write of the file at [path] was requested and isn't finished.
  static bool isWriting(String path) => _writes.containsKey(_key(path));

  /// Whether any path starting with [prefix] is being written,
  /// i.e. whether [waitForWrites] would have to wait.
  static bool hasWrites(String prefix) {
    if (_writes.isEmpty) return false;
    prefix = _key(prefix);
    return _writes.keys.any((path) => path.startsWith(prefix));
  }

  /// Runs [write] after the earlier writes of [path], in the order of the
  /// calls, so that the last one wins. Other paths don't wait for each other.
  static Future<void> inOrder(String path, Future<void> Function() write) {
    final key = _key(path);
    final previous = _writes[key];
    final result = previous == null ? write() : previous.then((_) => write());

    late final Future<void> done;
    void finish([_]) {
      if (identical(_writes[key], done)) _writes.remove(key);
    }

    done = result.then(finish, onError: finish);
    _writes[key] = done;
    return result;
  }

  /// Waits until no path starting with [prefix] is being written, which
  /// includes the assets of a note and the contents of a folder.
  ///
  /// Call this right before a file is moved or deleted. Otherwise the end of
  /// the write would bring it back at its old path.
  static Future<void> waitForWrites(String prefix) async {
    prefix = _key(prefix);
    while (true) {
      final writes = [
        for (final MapEntry(key: path, value: write) in _writes.entries)
          if (path.startsWith(prefix)) write,
      ];
      if (writes.isEmpty) return;
      await Future.wait(writes);
    }
  }

  /// Writes a complete copy to the trash folder of [root], which is on the
  /// same file system but hidden from listings and sync, then renames it.
  ///
  /// If this throws, [target] is unchanged.
  static Future<void> replace(
    File target,
    List<int> bytes, {
    required String root,
    DateTime? lastModified,
  }) async {
    final name = '$_session-${_tempCounter++}$tempSuffix';
    var temp = File('$root${TrashManager.rootPath}/$name');

    Future<void> writeAndRename() async {
      // Without the flush, the rename could reach the disk before the contents
      await temp.writeAsBytes(bytes, flush: true);
      if (lastModified != null) await temp.setLastModified(lastModified);
      await _rename(temp, target);
    }

    try {
      await temp.parent.create(recursive: true);
      try {
        await writeAndRename();
      } on FileSystemException catch (e) {
        if (!_isOnOtherFileSystem(e)) rethrow;
        // The note is in a linked folder. A file next to it is just as safe,
        // and hidden by its name, see [TrashManager.isTrashPath].
        await temp.delete();
        temp = File('${target.parent.path}/$name');
        await writeAndRename();
      }
    } catch (_) {
      try {
        if (temp.existsSync()) await temp.delete();
      } on FileSystemException catch (e, st) {
        log.warning('Failed to delete a temporary file', e, st);
      }
      rethrow;
    }
  }

  static Future<void> _rename(File temp, File target) async {
    for (var delay = 10; ; delay *= 2) {
      try {
        await debugBeforeRename?.call(temp, target);
        await temp.rename(target.path);
        return;
      } on FileSystemException catch (e) {
        if (delay > 640 || !_isLocked(e)) rethrow;
        // The same error, but waiting doesn't help
        if (Directory(target.path).existsSync()) rethrow;
        await Future<void>.delayed(Duration(milliseconds: delay));
      }
    }
  }

  /// Windows can't replace a file while it's being read, e.g. for a preview.
  static bool _isLocked(FileSystemException e) =>
      Platform.isWindows &&
      // access denied, sharing violation, lock violation
      const [5, 32, 33].contains(e.osError?.errorCode);

  static bool _isOnOtherFileSystem(FileSystemException e) =>
      // ERROR_NOT_SAME_DEVICE and EXDEV
      e.osError?.errorCode == (Platform.isWindows ? 17 : 18);

  /// Deletes what was left in the trash folder of [root] when the app was
  /// killed, including the temporary files of others.
  ///
  /// Trashed notes are always in folders, which this doesn't touch. Recent
  /// files are kept, as another process or isolate could be writing them.
  static Future<void> deleteLeftovers(String root, {DateTime? now}) async {
    final folder = Directory('$root${TrashManager.rootPath}');
    if (!folder.existsSync()) return;
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.tmp')) continue;
      try {
        // Not the sync version, so that the UI isn't blocked
        // ignore: avoid_slow_async_io
        final stat = await entity.stat();
        if (!isOlderThan(stat, temporaryAge, now ?? DateTime.now())) continue;
        await entity.delete();
      } on FileSystemException catch (e, st) {
        log.warning('Failed to delete a leftover file', e, st);
      }
    }
  }
}
