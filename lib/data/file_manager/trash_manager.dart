import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/file_manager/favourites.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/file_replacer.dart';
import 'package:saber/data/file_manager/note_usage.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/data/nextcloud/saber_syncer.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/pages/editor/editor.dart';

/// A deleted note (or stray file) in the trash.
class TrashItem {
  new _({
    required this.id,
    required this.originalPath,
    required this.deletedAt,
    required this.hasMetadata,
    required this.modified,
    required this.restoringTo,
  });

  /// The name of this item's folder inside the trash.
  final String id;

  /// Where the main file was, e.g. `/folder/note.sbn2`.
  final String originalPath;

  /// Null if unknown, in which case the item is never purged.
  final DateTime? deletedAt;

  /// Whether the metadata file could be read.
  final bool hasMetadata;

  /// File name to its last modified time (ms) before it was deleted.
  final Map<String, int> modified;

  /// File name to target path, only set while a restore is in progress.
  final Map<String, String>? restoringTo;

  String get fileName =>
      originalPath.substring(originalPath.lastIndexOf('/') + 1);

  /// The note name, without its extension.
  String get name {
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      if (fileName.endsWith(extension)) {
        return fileName.substring(0, fileName.length - extension.length);
      }
    }
    return fileName;
  }

  /// The original folder, including the trailing slash.
  String get parentFolder =>
      originalPath.substring(0, originalPath.lastIndexOf('/') + 1);

  File? get previewFile {
    final file = File('${TrashManager._filesDir(id).path}/$fileName.p');
    return file.existsSync() ? file : null;
  }

  /// The number of days before this item is purged,
  /// or null if it won't be purged automatically.
  int? daysLeft([DateTime? now]) {
    final age = TrashManager._age(this, now ?? DateTime.now());
    if (age == null) return null;
    final left = TrashManager.retention - age;
    if (left <= Duration.zero) return 0;
    return (left.inSeconds / Duration.secondsPerDay).ceil();
  }
}

/// Moves deleted notes into a hidden folder under the documents directory,
/// from where they can be restored.
///
/// Layout: `/.saber_trash/<id>/trash.json` and `/.saber_trash/<id>/files/*`,
/// where the files keep their original names.
///
/// Files are only ever renamed, never copied, and never over another file.
/// The main note file is always moved last (both ways), so an item
/// which contains its main file is complete unless a restore was started.
class TrashManager {
  // disable constructor
  new _();

  static final log = Logger('TrashManager');

  static const directoryName = '.saber_trash';
  static const rootPath = '/$directoryName';
  static const _hiddenFolders = {directoryName, flashcardsFolder};
  static const retention = Duration(days: 15);
  static const metadataName = 'trash.json';

  /// Deletion times before this come from a wrong clock.
  static final _earliestPlausibleDate = DateTime.utc(2025);

  /// Groups a note with its assets: (base name, extension, asset suffix).
  static final _noteFileRegex = RegExp(r'^(.*)(\.sbn2?)(\.(?:\d+|p))?$');

  /// Incremented whenever the contents of the trash change.
  static final changes = ValueNotifier(0);

  /// Called before each file is moved, so tests can simulate failures.
  @visibleForTesting
  static Future<void> Function(String from, String to)? debugBeforeRename;

  static var _idCounter = 0;
  static Future<void> _queue = Future.value();

  /// Futures made in a widget test never complete for the next one.
  @visibleForTesting
  static void resetQueueForTest() => _queue = Future.value();

  /// Runs [action] after all previously queued trash operations.
  static Future<T> _locked<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Whether [path] (relative to the documents directory) is in the trash,
  /// or in the folder with the flashcards, which is hidden in the same way:
  /// neither listed, watched, synced nor available to the user or Claude.
  /// The same goes for temporary files of [FileReplacer] anywhere else.
  static bool isTrashPath(String path) {
    var normalised = path.replaceAll('\\', '/').replaceAll(RegExp('/+'), '/');
    if (!normalised.startsWith('/')) normalised = '/$normalised';
    normalised = normalised.toLowerCase();
    if (normalised.endsWith(FileReplacer.tempSuffix)) return true;
    return _hiddenFolders.any(
      (folder) =>
          normalised == '/$folder' || normalised.startsWith('/$folder/'),
    );
  }

  /// Whether the user may not use [name] for a note or folder.
  static bool isReservedName(String name) => _hiddenFolders.contains(
    name.trim().replaceFirst(RegExp(r'[. ]+$'), '').toLowerCase(),
  );

  static String _abs(String relativePath) =>
      '${FileManager.documentsDirectory}$relativePath';
  static Directory _root() => Directory(_abs(rootPath));
  static Directory _itemDir(String id) => Directory('${_root().path}/$id');
  static Directory _filesDir(String id) =>
      Directory('${_itemDir(id).path}/files');

  static String _basename(String path) =>
      path.substring(path.replaceAll('\\', '/').lastIndexOf('/') + 1);

  static List<String> _fileNames(Directory directory) {
    if (!directory.existsSync()) return [];
    return directory
        .listSync(followLinks: false)
        .whereType<File>()
        .map((file) => _basename(file.path))
        .toList();
  }

  static List<String> _itemIds() {
    final root = _root();
    if (!root.existsSync()) return [];
    return root
        .listSync(followLinks: false)
        .whereType<Directory>()
        .map((directory) => _basename(directory.path))
        .toList();
  }

  static bool _exists(String absolutePath) =>
      FileSystemEntity.typeSync(absolutePath, followLinks: false) !=
      FileSystemEntityType.notFound;

  /// Renames a file, refusing to overwrite anything.
  static Future<void> _rename(String from, String to) async {
    await debugBeforeRename?.call(from, to);
    await FileReplacer.waitForWrites(from);
    await FileReplacer.waitForWrites(to);
    if (_exists(to)) throw FileSystemException('Refusing to overwrite', to);
    await FileManager.trackChange(() => File(from).rename(to));
  }

  /// Undoes [moves], a list of (from, to) absolute paths.
  /// Files that can't be moved back stay where they are, to be recovered.
  static Future<void> _undo(List<(String, String)> moves) async {
    for (final (from, to) in moves.reversed) {
      try {
        if (!File(to).existsSync()) continue;
        await _rename(to, from);
      } catch (e, st) {
        log.severe('Failed to move $to back to $from: $e', e, st);
      }
    }
  }

  static Future<void> _writeMetadata(
    String id, {
    required String originalPath,
    required DateTime? deletedAt,
    required Map<String, int> modified,
    Map<String, String>? restoringTo,
  }) async {
    final path = '${_itemDir(id).path}/$metadataName';
    final temp = File('$path.tmp');
    await temp.writeAsString(
      jsonEncode({
        'version': 1,
        'originalPath': originalPath,
        'deletedAt': ?deletedAt?.toUtc().toIso8601String(),
        'files': modified,
        'restoringTo': ?restoringTo,
      }),
      flush: true,
    );
    await temp.rename(path);
  }

  static bool _isValidPath(String path) {
    if (!path.startsWith('/') || path.endsWith('/')) return false;
    final segments = path.split(RegExp(r'[\\/]'));
    if (segments.contains('..') || segments.contains('.')) return false;
    return !isTrashPath(path);
  }

  static TrashItem? _readItem(String id) {
    final fileNames = _fileNames(_filesDir(id));
    try {
      final file = File('${_itemDir(id).path}/$metadataName');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final originalPath = json['originalPath'] as String;
      if (!_isValidPath(originalPath)) {
        throw FormatException('Invalid original path: $originalPath');
      }
      final deletedAt = json['deletedAt'];
      final restoringTo = json['restoringTo'];
      return TrashItem._(
        id: id,
        originalPath: originalPath,
        deletedAt: deletedAt is String ? DateTime.tryParse(deletedAt) : null,
        hasMetadata: true,
        modified: Map<String, int>.from(json['files'] as Map? ?? {}),
        restoringTo: restoringTo is Map
            ? Map<String, String>.from(restoringTo)
            : null,
      );
    } catch (e) {
      if (fileNames.isEmpty) return null;
      log.warning('Trash item $id has no readable metadata: $e');
      fileNames.sort();
      final main = fileNames.firstWhere(
        (name) =>
            name.endsWith(Editor.extension) ||
            name.endsWith(Editor.extensionOldJson),
        orElse: () => fileNames.first,
      );
      return TrashItem._(
        id: id,
        originalPath: '/$main',
        deletedAt: null,
        hasMetadata: false,
        modified: const {},
        restoringTo: null,
      );
    }
  }

  /// Deletes the item folder if it contains no files.
  static Future<void> _removeItemIfEmpty(String id) async {
    final item = _itemDir(id);
    if (!item.existsSync()) return;
    final files = _filesDir(id);
    if (files.existsSync() && files.listSync(followLinks: false).isNotEmpty) {
      return;
    }
    await item.delete(recursive: true);
  }

  /// Moves the given notes (paths without extensions) to the trash.
  ///
  /// Throws if this fails, in which case nothing is deleted.
  static Future<void> trashNotes(List<String> notePaths, {DateTime? now}) {
    final paths = List.of(notePaths);
    return _locked(() async {
      final groups = <List<String>>[];
      for (var notePath in paths.toSet()) {
        if (!notePath.startsWith('/')) notePath = '/$notePath';
        if (isTrashPath(notePath)) continue;
        await FileReplacer.waitForWrites(_abs('$notePath.'));
        final parent = notePath.substring(0, notePath.lastIndexOf('/') + 1);
        final base = _basename(notePath);
        final files = <String>[];
        var hasMain = false;
        for (final name in _fileNames(Directory(_abs(parent)))) {
          final match = _noteFileRegex.firstMatch(name);
          if (match == null || match[1] != base) continue;
          if (match[3] == null) hasMain = true;
          files.add('$parent$name');
        }
        if (hasMain) groups.add(files);
      }
      await _trashGroups(groups, now ?? DateTime.now());
    });
  }

  /// Moves every file in [directoryPath] to the trash,
  /// then removes the emptied folders.
  ///
  /// Throws if the files can't be moved, in which case nothing is deleted.
  static Future<void> trashDirectory(String directoryPath, {DateTime? now}) {
    return _locked(() async {
      var path = directoryPath.replaceAll(RegExp('/+'), '/');
      if (!path.startsWith('/')) path = '/$path';
      if (path.endsWith('/')) path = path.substring(0, path.length - 1);
      if (path.isEmpty || isTrashPath(path)) {
        throw ArgumentError.value(directoryPath, 'directoryPath');
      }

      final directory = Directory(_abs(path));
      if (!directory.existsSync()) return;

      await FileReplacer.waitForWrites('${directory.path}/');

      final byNote = <String, List<String>>{};
      final others = <List<String>>[];
      final subdirectories = <Directory>[];
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is Directory) subdirectories.add(entity);
        if (entity is! File) continue;
        final relative = entity.path
            .substring(FileManager.documentsDirectory.length)
            .replaceAll('\\', '/');
        final parent = relative.substring(0, relative.lastIndexOf('/') + 1);
        final match = _noteFileRegex.firstMatch(_basename(relative));
        if (match == null) {
          others.add([relative]);
        } else {
          (byNote['$parent${match[1]}'] ??= []).add(relative);
        }
      }

      final groups = <List<String>>[];
      for (final files in byNote.values) {
        if (files.any(
          (file) => _noteFileRegex.firstMatch(_basename(file))![3] == null,
        )) {
          groups.add(files);
        } else {
          // assets without a note
          groups.addAll(files.map((file) => [file]));
        }
      }
      await _trashGroups([...groups, ...others], now ?? DateTime.now());

      // Non-recursive deletes, so nothing with contents is ever removed
      subdirectories.sort((a, b) => b.path.length.compareTo(a.path.length));
      for (final subdirectory in [...subdirectories, directory]) {
        try {
          await subdirectory.delete();
        } on FileSystemException catch (e, st) {
          log.warning('Failed to remove folder ${subdirectory.path}', e, st);
        }
      }
    });
  }

  /// Moves [files], which have lost their note, to the trash as one item.
  ///
  /// [isUnused] is checked once it's this operation's turn.
  /// Returns whether the files were moved. Throws if that fails,
  /// in which case nothing is moved.
  static Future<bool> trashLooseFiles(
    List<String> files, {
    required bool Function() isUnused,
    DateTime? now,
  }) {
    final group = List.of(files);
    return _locked(() async {
      if (group.isEmpty || !isUnused()) return false;
      await _trashGroups([group], now ?? DateTime.now());
      return true;
    });
  }

  /// The order in which the files of a note are moved:
  /// assets first, the main file last (`.sbn2` after `.sbn`).
  static int _moveOrder(String path) {
    if (path.endsWith(Editor.extension)) return 2;
    if (path.endsWith(Editor.extensionOldJson)) return 1;
    return 0;
  }

  /// Each group becomes one item. Either all groups are moved or none.
  static Future<void> _trashGroups(
    List<List<String>> groups,
    DateTime now,
  ) async {
    final moves = <(String, String)>[];
    final ids = <String>[];
    final moved = <String>[];
    try {
      for (final group in groups) {
        group.sort((a, b) => _moveOrder(a).compareTo(_moveOrder(b)));

        String id;
        do {
          id = '${now.microsecondsSinceEpoch}-${_idCounter++}';
        } while (_exists(_itemDir(id).path));
        await _filesDir(id).create(recursive: true);
        ids.add(id);

        await _writeMetadata(
          id,
          originalPath: group.last,
          deletedAt: now,
          modified: {
            for (final path in group)
              _basename(path): File(_abs(path))
                  .lastModifiedSync()
                  .millisecondsSinceEpoch,
          },
        );

        for (final path in group) {
          final from = _abs(path);
          final to = '${_filesDir(id).path}/${_basename(path)}';
          await _rename(from, to);
          moves.add((from, to));
          moved.add(path);
        }
      }
    } catch (e, st) {
      log.severe('Failed to move files to the trash: $e', e, st);
      await _undo(moves);
      for (final id in ids) {
        await _removeItemIfEmpty(id);
      }
      changes.value++;
      rethrow;
    }

    if (moved.isEmpty) return;
    for (var i = 0; i < groups.length; ++i) {
      Favourites.onTrashed(ids[i], groups[i].last);
    }
    stows.recentFiles.value.removeWhere(moved.contains);
    stows.recentFiles.notifyListeners();
    for (final path in moved) {
      NoteUsage.onFileRemoved(path);
      FileManager.broadcastFileWrite(FileOperationType.delete, path);
      // The file is gone locally, so this deletes it on the server
      syncer.uploader.enqueueRel(path);
    }
    changes.value++;
  }

  /// Whether there's anything to show in the trash.
  static bool get hasItems {
    try {
      return _itemIds().any((id) => _fileNames(_filesDir(id)).isNotEmpty);
    } catch (e) {
      log.warning('Failed to check the trash: $e');
      return false;
    }
  }

  /// The number of items in the trash.
  static int get itemCount {
    try {
      return _itemIds()
          .where((id) => _fileNames(_filesDir(id)).isNotEmpty)
          .length;
    } catch (e) {
      log.warning('Failed to check the trash: $e');
      return 0;
    }
  }

  /// The items in the trash, most recently deleted first.
  static Future<List<TrashItem>> listItems() => _locked(() async {
    final items = [
      for (final id in _itemIds())
        if (_fileNames(_filesDir(id)).isNotEmpty) ?_readItem(id),
    ];
    final unknown = DateTime(0);
    items.sort(
      (a, b) => (b.deletedAt ?? unknown).compareTo(a.deletedAt ?? unknown),
    );
    return items;
  });

  /// Whether nothing at [parent] uses the note name [base].
  static bool _isNameFree(String parent, String base) {
    final directory = Directory(_abs(parent));
    if (!directory.existsSync()) return true;
    final lowerBase = base.toLowerCase();
    return directory.listSync(followLinks: false).every((entity) {
      final match = _noteFileRegex.firstMatch(
        _basename(entity.path).toLowerCase(),
      );
      return match == null || match[1] != lowerBase;
    });
  }

  /// Chooses where each file of [item] should be restored to.
  static Future<Map<String, String>> _restoreTargets(
    TrashItem item,
    List<String> fileNames,
  ) async {
    final parent = item.parentFolder;
    final targets = <String, String>{};

    final isNote = item.name != item.fileName;
    String? newBase;
    if (isNote) {
      final original = '$parent${item.name}';
      newBase = await FileManager.suffixFilePathToMakeItUnique(original);
      // Also avoid assets left behind without a note
      for (var i = 2; !_isNameFree(parent, _basename(newBase!)); ++i) {
        newBase = await FileManager.suffixFilePathToMakeItUnique(
          '$original ($i)',
        );
      }
    }

    for (final name in fileNames) {
      final match = _noteFileRegex.firstMatch(name);
      if (newBase != null && match != null && match[1] == item.name) {
        targets[name] = '$newBase${name.substring(item.name.length)}';
      } else {
        var target = '$parent$name';
        for (var i = 2; _exists(_abs(target)); ++i) {
          target = '$parent($i) $name';
        }
        targets[name] = target;
      }
    }
    return targets;
  }

  /// Moves an item back to its original folder, without overwriting anything.
  /// Returns the path of the restored main file.
  static Future<String?> restore(String id) => _locked(() async {
    final item = _readItem(id);
    final fileNames = _fileNames(_filesDir(id));
    if (item == null || fileNames.isEmpty) return null;

    fileNames.sort((a, b) {
      if (a == item.fileName) return 1;
      if (b == item.fileName) return -1;
      return _moveOrder(a).compareTo(_moveOrder(b));
    });

    await Directory(_abs(item.parentFolder)).create(recursive: true);
    final targets = await _restoreTargets(item, fileNames);
    await _writeMetadata(
      id,
      originalPath: item.originalPath,
      deletedAt: item.deletedAt,
      modified: item.modified,
      restoringTo: targets,
    );

    final moves = <(String, String)>[];
    try {
      // Newer than the deletion on the server, so sync doesn't delete it again
      final now = DateTime.now();
      for (final name in fileNames) {
        try {
          await File('${_filesDir(id).path}/$name').setLastModified(now);
        } on FileSystemException catch (e, st) {
          // Only matters for sync, so it mustn't prevent the restore
          log.warning('Failed to update the modified time of $name', e, st);
        }
      }

      for (final name in fileNames) {
        final from = '${_filesDir(id).path}/$name';
        final to = _abs(targets[name]!);
        await _rename(from, to);
        moves.add((from, to));
      }
    } catch (e, st) {
      log.severe('Failed to restore ${item.originalPath}: $e', e, st);
      await _undo(moves);
      await _writeMetadata(
        id,
        originalPath: item.originalPath,
        deletedAt: item.deletedAt,
        modified: item.modified,
      );
      rethrow;
    }

    try {
      await _removeItemIfEmpty(id);
    } on FileSystemException catch (e, st) {
      log.warning('Failed to remove restored trash item $id', e, st);
    }

    for (final target in targets.values) {
      stows.fileSyncAlreadyDeleted.value.remove(target);
      FileManager.broadcastFileWrite(FileOperationType.write, target);
      syncer.uploader.enqueueRel(target);
    }
    stows.fileSyncAlreadyDeleted.notifyListeners();
    Favourites.onRestored(id, targets[fileNames.last]!);
    changes.value++;
    return targets[fileNames.last];
  });

  /// Permanently deletes the given items.
  static Future<void> deleteForever(Iterable<String> ids) {
    final list = List.of(ids);
    return _locked(() async {
      try {
        for (final id in list) {
          await _deleteItem(id);
        }
      } finally {
        changes.value++;
      }
    });
  }

  static Future<void> _deleteItem(String id) async {
    // Guard against deleting anything outside of an item folder
    if (!_itemIds().contains(id)) return;
    await _itemDir(id).delete(recursive: true);
    Favourites.onTrashItemDeleted(id);
  }

  /// How long ago [item] was deleted, or null if that can't be trusted.
  static Duration? _age(TrashItem item, DateTime now) {
    final deletedAt = item.deletedAt;
    if (deletedAt == null) return null;
    if (deletedAt.isBefore(_earliestPlausibleDate)) return null;
    final age = now.difference(deletedAt);
    return age.isNegative ? null : age;
  }

  /// Permanently deletes items which were deleted [retention] ago.
  static Future<void> purgeExpired({DateTime? now}) => _locked(() async {
    for (final id in _itemIds()) {
      final item = _readItem(id);
      if (item == null || item.restoringTo != null) continue;
      final age = _age(item, now ?? DateTime.now());
      if (age == null || age < retention) continue;
      try {
        await _deleteItem(id);
        changes.value++;
      } catch (e, st) {
        log.warning('Failed to purge ${item.originalPath}', e, st);
      }
    }
  });

  /// Finishes or undoes moves which were interrupted, e.g. by the app closing.
  static Future<void> recover() => _locked(() async {
    for (final id in _itemIds()) {
      try {
        await _recoverItem(id);
      } catch (e, st) {
        log.severe('Failed to recover trash item $id: $e', e, st);
      }
    }
    changes.value++;
  });

  static Future<void> _recoverItem(String id) async {
    final item = _readItem(id);
    final fileNames = _fileNames(_filesDir(id));
    if (item == null || !item.hasMetadata) return _removeItemIfEmpty(id);

    final restoringTo = item.restoringTo;
    String inItem(String name) => '${_filesDir(id).path}/$name';

    if (!fileNames.contains(item.fileName)) {
      final restoredTo = restoringTo?[item.fileName];
      final restored =
          restoredTo != null && File(_abs(restoredTo)).existsSync();
      if (!restored && File(_abs(item.originalPath)).existsSync()) {
        // Interrupted while deleting: the note is still in place
        for (final name in fileNames) {
          final target = _abs('${item.parentFolder}$name');
          if (!_exists(target)) await _rename(inItem(name), target);
        }
      }
    } else if (restoringTo != null) {
      // Interrupted while restoring: move everything back into the trash
      final mainTarget = restoringTo[item.fileName];
      if (mainTarget != null && !_exists(_abs(mainTarget))) {
        for (final MapEntry(key: name, value: target) in restoringTo.entries) {
          if (fileNames.contains(name)) continue;
          if (!_isValidPath(target) || !File(_abs(target)).existsSync()) {
            continue;
          }
          await _rename(_abs(target), inItem(_basename(name)));
        }
      }
      await _writeMetadata(
        id,
        originalPath: item.originalPath,
        deletedAt: item.deletedAt,
        modified: item.modified,
      );
    }

    await _removeItemIfEmpty(id);
  }

  /// Recovers interrupted moves, purges expired items
  /// and deletes unfinished temporary files.
  /// Never throws, so that the app can always start.
  static Future<void> cleanUpAtStartup({DateTime? now}) async {
    try {
      await recover();
      await purgeExpired(now: now);
    } catch (e, st) {
      log.severe('Failed to clean up the trash: $e', e, st);
    }
    try {
      await FileReplacer.deleteLeftovers(
        FileManager.documentsDirectory,
        now: now,
      );
    } catch (e, st) {
      log.warning('Failed to delete temporary files', e, st);
    }
  }

  /// Whether the server's copy of [relativePath] is one which was
  /// moved to the trash (and not a newer one, e.g. from another device).
  static bool isTrashedVersion(
    String relativePath,
    DateTime? remoteLastModified,
  ) {
    if (remoteLastModified == null) return false;
    try {
      final parent = relativePath.substring(
        0,
        relativePath.lastIndexOf('/') + 1,
      );
      final name = _basename(relativePath);
      for (final id in _itemIds()) {
        final item = _readItem(id);
        if (item == null || item.parentFolder != parent) continue;
        final millis = item.modified[name];
        if (millis == null) continue;

        var modified = DateTime.fromMillisecondsSinceEpoch(millis);
        // See SaberSyncInterface.uploadRemoteFile
        final resyncDate = stows.fileSyncResyncEverythingDate.value;
        if (modified.isBefore(resyncDate)) modified = resyncDate;

        final limit = modified.add(const Duration(seconds: 1));
        if (!remoteLastModified.isAfter(limit)) return true;
      }
    } catch (e, st) {
      log.warning('Failed to check the trash for $relativePath', e, st);
    }
    return false;
  }
}
