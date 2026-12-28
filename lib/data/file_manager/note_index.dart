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

  /// Incremented whenever a preview image changes.
  static final previews = ValueNotifier(0);

  // Lives as long as the app
  // ignore: cancel_subscriptions
  static StreamSubscription<FileOperation>? _subscription;
  static var _scanning = false;
  static var _outdated = false;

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
      unawaited(refresh());
    }
  }

  /// Rescans, coalescing calls made while a scan is running.
  static Future<void> refresh() async {
    _outdated = true;
    if (_scanning) return;
    _scanning = true;
    try {
      while (_outdated) {
        _outdated = false;
        notes.value = await scan();
      }
    } catch (e, st) {
      log.warning('Failed to list the notes', e, st);
    } finally {
      _scanning = false;
    }
  }

  static Future<Map<String, DateTime>> scan() async {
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
