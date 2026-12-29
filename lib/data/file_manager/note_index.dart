import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:logging/logging.dart';
import 'package:saber/components/home/thumbnail_image.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/pages/editor/editor.dart';

/// The paths of all notes and when they were last modified,
/// found without reading any note file.
class NoteIndex {
  // disable constructor
  new _();

  static final log = Logger('NoteIndex');

  /// Note paths (without extensions) to last modified times.
  /// Null until the first scan has finished.
  static final notes = ValueNotifier<Map<String, DateTime>?>(null);

  /// How often all notes were listed.
  @visibleForTesting
  static var debugScans = 0;

  /// Incremented whenever a preview image changes.
  static final previews = ValueNotifier(0);

  // Lives as long as the app
  // ignore: cancel_subscriptions
  static StreamSubscription<FileOperation>? _subscription;
  static var _scanning = false;

  /// Whether everything has to be listed again.
  static var _outdated = false;

  /// The paths written or deleted since the last update.
  static final _changedPaths = <String>{};

  /// Starts keeping [notes] up to date, and rescans.
  static void watch() {
    _subscription ??= FileManager.fileWriteStream.stream.listen(_onFileWrite);
    unawaited(refresh());
  }

  static void _onFileWrite(FileOperation event) {
    if (event.filePath.endsWith('.p')) {
      ThumbnailImage.evict(FileImage(FileManager.getFile(event.filePath)));
      previews.value++;
    } else if (!FileManager.assetFileRegex.hasMatch(event.filePath)) {
      _changedPaths.add(event.filePath.replaceAll('\\', '/'));
      unawaited(_update());
    }
  }

  /// Rescans, coalescing calls made while a scan is running.
  static Future<void> refresh() {
    _outdated = true;
    return _update();
  }

  static Future<void> _update() async {
    if (_scanning) return;
    _scanning = true;
    try {
      while (_outdated || _changedPaths.isNotEmpty) {
        final paths = _changedPaths.toList();
        _changedPaths.clear();
        final known = notes.value;
        final updated = _outdated || known == null
            ? null
            : await _withChanges(known, paths);
        if (updated == null) {
          _outdated = false;
          notes.value = await scan();
        } else if (!mapEquals(updated, known)) {
          notes.value = updated;
        }
      }
    } catch (e, st) {
      log.warning('Failed to list the notes', e, st);
    } finally {
      _scanning = false;
    }
  }

  /// [known] with only the notes at [paths] checked again, since saving one
  /// note shouldn't read the details of all of them.
  ///
  /// Returns null if that isn't enough, e.g. because a folder was changed.
  static Future<Map<String, DateTime>?> _withChanges(
    Map<String, DateTime> known,
    List<String> paths,
  ) async {
    final updated = {...known};
    for (final path in paths) {
      if (!path.startsWith('/')) return null;
      if (TrashManager.isTrashPath(path) || Editor.isReservedPath(path)) {
        continue;
      }
      // ignore: avoid_slow_async_io
      if (await FileSystemEntity.isDirectory(FileManager.getFile(path).path)) {
        return null;
      }

      FileStat? stat;
      for (final extension in [Editor.extension, Editor.extensionOldJson]) {
        // Not the sync version, so that the UI isn't blocked
        // ignore: avoid_slow_async_io
        stat = await FileManager.getFile('$path$extension').stat();
        if (stat.type == .file) break;
      }
      if (stat!.type == .file) {
        updated[path] = stat.modified;
      } else if (updated.remove(path) == null) {
        return null;
      }
    }
    return updated;
  }

  static Future<Map<String, DateTime>> scan() async {
    debugScans++;
    final found = <String, DateTime>{};
    final root = Directory(FileManager.documentsDirectory);
    if (!root.existsSync()) return found;

    final entities = root
        .list(recursive: true, followLinks: false)
        .handleError(
          (Object e) => log.warning('Failed to list a folder: $e'),
          test: (e) => e is FileSystemException,
        );
    await for (final entity in entities) {
      if (entity is! File) continue;
      var path = entity.path.substring(root.path.length).replaceAll('\\', '/');
      if (!path.startsWith('/')) path = '/$path';
      if (TrashManager.isTrashPath(path)) continue;

      final String extension;
      if (path.endsWith(Editor.extension)) {
        extension = Editor.extension;
      } else if (path.endsWith(Editor.extensionOldJson)) {
        extension = Editor.extensionOldJson;
      } else {
        continue;
      }
      final notePath = path.substring(0, path.length - extension.length);
      if (Editor.isReservedPath(notePath)) continue;

      // Not the sync version, so that the UI isn't blocked
      // ignore: avoid_slow_async_io
      final modified = (await entity.stat()).modified;
      if (extension == Editor.extension || !found.containsKey(notePath)) {
        found[notePath] = modified;
      }
    }
    return found;
  }

  /// Lowercases [text], treating all the Turkish forms of "i" as the same.
  static String fold(String text) => text
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .replaceAll('ı', 'i')
      .toLowerCase();

  static String nameOf(String notePath) =>
      notePath.substring(notePath.lastIndexOf('/') + 1);

  /// The notes in [notePaths] whose names contain [query].
  static List<String> search(Iterable<String> notePaths, String query) {
    final needle = fold(query.trim());
    return [
      for (final path in notePaths)
        if (fold(nameOf(path)).contains(needle)) path,
    ];
  }
}
