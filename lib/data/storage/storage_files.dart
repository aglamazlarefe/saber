import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:saber/data/file_manager/trash_manager.dart';

// The rules for what counts as unused, shared by the scan and the clean-up.
// Nothing here may use the state of the main isolate.

/// Assets are written before the note they belong to,
/// so recent ones could be part of a save, import or download.
const orphanAge = Duration(days: 7);
const temporaryAge = Duration(days: 1);

/// Folders of the app inside the temporary directory.
const temporaryFolders = ['bulk_import', 'word_import', 'saber_backup_import'];

/// Written by [TrashManager] just before it replaces `trash.json`.
const trashLeftoverName = '${TrashManager.metadataName}.tmp';

enum NoteFileType { main, asset, cover }

/// The name of a file that belongs to a note, e.g. `note.sbn2.0`.
class const NoteFileName._(final String note, final NoteFileType type) {
  static final _regex = RegExp(r'^(.+)\.sbn2?(?:\.(\d+|p))?$');

  /// Returns null if [name] isn't exactly a name that the app uses.
  static NoteFileName? parse(String name) {
    final match = _regex.firstMatch(name);
    if (match == null) return null;
    return NoteFileName._(match[1]!, switch (match[2]) {
      null => .main,
      'p' => .cover,
      _ => .asset,
    });
  }
}

/// Whether the file is certainly older than [age].
bool isOlderThan(FileStat stat, Duration age, DateTime now) {
  // Downloads get the modified time of the server, but `changed` is always
  // when this file was written or moved (created, on Windows).
  final latest = stat.changed.isAfter(stat.modified)
      ? stat.changed
      : stat.modified;
  return now.difference(latest) > age;
}

/// Whether [path] is inside [root], with no links in between.
bool isInsideWithoutLinks(String path, String root) {
  if (!p.isWithin(root, path)) return false;
  var current = root;
  for (final segment in p.split(p.relative(path, from: root))) {
    current = p.join(current, segment);
    if (FileSystemEntity.isLinkSync(current)) return false;
  }
  return true;
}

/// The size of [path] in one of the [temporaryFolders],
/// or null if it may still be in use or isn't known to be from the app.
int? unusedTemporarySize(
  String path, {
  required String temp,
  required DateTime now,
  required int processId,
}) {
  final folder = p.dirname(path);
  final name = p.basename(path);
  if (!p.equals(p.dirname(folder), temp)) return null;
  if (!temporaryFolders.contains(p.basename(folder))) return null;
  // An open editor may still read a file made by this run of the app
  if (name.startsWith('$processId-')) return null;
  if (!isInsideWithoutLinks(path, temp)) return null;

  try {
    if (FileSystemEntity.isFileSync(path)) {
      final stat = FileStat.statSync(path);
      return isOlderThan(stat, temporaryAge, now) ? stat.size : null;
    }
    final directory = Directory(path);
    if (!isOlderThan(directory.statSync(), temporaryAge, now)) return null;
    var size = 0;
    for (final entity in directory.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is Link) return null;
      final stat = entity.statSync();
      if (!isOlderThan(stat, temporaryAge, now)) return null;
      if (entity is File) size += stat.size;
    }
    return size;
  } on FileSystemException {
    return null;
  }
}

/// The size of a [trashLeftoverName] file at [path], or null if it's needed.
int? unusedTrashLeftoverSize(
  String path, {
  required String root,
  required DateTime now,
}) {
  if (p.basename(path) != trashLeftoverName) return null;
  final item = p.dirname(path);
  if (!p.equals(p.dirname(item), '$root${TrashManager.rootPath}')) return null;
  if (!isInsideWithoutLinks(path, root)) return null;
  if (!FileSystemEntity.isFileSync(path)) return null;
  // Without it, this file could be the only record of where the note was
  if (!File(p.join(item, TrashManager.metadataName)).existsSync()) return null;
  final stat = FileStat.statSync(path);
  return isOlderThan(stat, temporaryAge, now) ? stat.size : null;
}
