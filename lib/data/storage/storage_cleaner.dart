import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/storage/storage_files.dart';
import 'package:saber/data/storage/storage_report.dart';
import 'package:saber/pages/editor/editor.dart';

/// Deletes files which are certainly unused.
class StorageCleaner {
  // disable constructor
  new _();

  static final log = Logger('StorageCleaner');

  /// Cleans up those of [items] which are still unused.
  ///
  /// This is the only place where the storage page deletes files, except for
  /// emptying the trash. Every item is checked again right before.
  static Future<CleanupResult> clean(
    StorageReport report,
    Iterable<CleanupItem> items, {
    DateTime? now,
  }) async {
    final result = CleanupResult();
    final temp = (await getTemporaryDirectory()).path;
    final trashed = await _notesInTrash();

    // The data folder was changed since the scan
    if (report.root != FileManager.documentsDirectory) {
      return result..skipped.addAll(items);
    }

    for (final item in items) {
      try {
        switch (item.kind) {
          case .temporary:
            final time = now ?? DateTime.now();
            final isInTrash = p.isWithin(report.root, item.path);
            final size = isInTrash
                ? unusedTrashLeftoverSize(
                    item.path,
                    root: report.root,
                    now: time,
                  )
                : unusedTemporarySize(
                    item.path,
                    temp: temp,
                    now: time,
                    processId: pid,
                  );
            if (size == null) {
              result.skipped.add(item);
              continue;
            }
            if (FileSystemEntity.isDirectorySync(item.path)) {
              await Directory(item.path).delete(recursive: true);
            } else {
              await File(item.path).delete();
            }
            result.freedBytes += size;
            result.deleted.add(item);
          case .covers:
            // No awaits between the check and the deletion
            final size = _unusedSize(item, trashed, now);
            if (size == null) {
              result.skipped.add(item);
              continue;
            }
            await Future.wait([
              for (final file in item.files)
                FileManager.deleteFile(file, alsoDeleteAssets: false),
            ]);
            result.freedBytes += size;
            result.deleted.add(item);
          case .parts:
            final moved = await TrashManager.trashLooseFiles(
              item.files,
              isUnused: () => _unusedSize(item, trashed, now) != null,
            );
            (moved ? result.movedToTrash : result.skipped).add(item);
        }
      } catch (e, st) {
        log.warning('Failed to clean up ${item.kind.name}: $e', e, st);
        result.failed.add(item);
      }
    }
    return result;
  }

  /// Removes what the scan couldn't know to be in use from [report].
  static Future<StorageReport> withoutUsedItems(StorageReport report) async {
    final trashed = await _notesInTrash();
    return StorageReport(
      root: report.root,
      sizes: report.sizes,
      notes: report.notes,
      cleanup: [
        for (final item in report.cleanup)
          if (item.kind == .temporary || !_isInUse(item.path, trashed)) item,
      ],
      incomplete: report.incomplete,
    );
  }

  /// The notes which are in the trash or are being restored from it,
  /// in lower case and without extensions.
  static Future<Set<String>> _notesInTrash() async => {
    for (final item in await TrashManager.listItems())
      for (final path in [item.originalPath, ...?item.restoringTo?.values])
        ?_noteOf(path)?.toLowerCase(),
  };

  static String? _noteOf(String path, {bool allowMain = true}) {
    final nameStart = path.lastIndexOf('/') + 1;
    final name = NoteFileName.parse(path.substring(nameStart));
    if (name == null || !allowMain && name.type == .main) return null;
    return '${path.substring(0, nameStart)}${name.note}';
  }

  static bool _isInUse(String note, Set<String> trashed) {
    // The note may exist on the server but not here (yet),
    // and its files would be deleted there too
    if (stows.loggedIn) return true;
    if (Editor.isReservedPath(note)) return true;
    final lowerNote = note.toLowerCase();
    if (trashed.contains(lowerNote)) return true;
    return OpenNotes.instance.notes.any(
      (open) => open.path.toLowerCase() == lowerNote,
    );
  }

  /// The size of the files in [item], or null if any of them could be needed.
  static int? _unusedSize(
    CleanupItem item,
    Set<String> trashed,
    DateTime? now,
  ) {
    if (item.files.isEmpty || _isInUse(item.path, trashed)) return null;

    final root = FileManager.documentsDirectory;
    var size = 0;
    for (final file in item.files) {
      if (TrashManager.isTrashPath(file)) return null;
      final note = _noteOf(file, allowMain: false);
      if (note?.toLowerCase() != item.path.toLowerCase()) return null;
      final absolute = '$root$file';
      if (!isInsideWithoutLinks(absolute, root)) return null;
      final stat = FileStat.statSync(absolute);
      if (stat.type != FileSystemEntityType.file) return null;
      if (!isOlderThan(stat, orphanAge, now ?? DateTime.now())) return null;
      size += stat.size;
    }

    // Any other file with this name means that something changed,
    // or that the note is stored in a way which isn't known here
    final expected = {for (final file in item.files) p.posix.basename(file)};
    final prefix = '${p.posix.basename(item.path)}.'.toLowerCase();
    for (final entity in Directory(
      p.dirname('$root${item.path}'),
    ).listSync(followLinks: false)) {
      if (entity is Directory) continue;
      final name = p.basename(entity.path);
      if (expected.contains(name)) continue;
      if (name.toLowerCase().startsWith(prefix)) return null;
    }
    return size;
  }
}
