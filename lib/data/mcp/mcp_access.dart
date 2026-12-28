import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/pages/editor/editor.dart';

/// Which folders the AI connection may see. Anything else behaves as if it
/// didn't exist, so callers answer "not found" for both.
class McpAccess {
  const new({this.allowAll = false, this.folders = const []});

  /// Every note (except those in the trash) is visible.
  final bool allowAll;

  /// Normalised folders, e.g. `/Physics`. Each covers its subfolders.
  final List<String> folders;

  bool get isEmpty => !allowAll && folders.isEmpty;

  /// Turns [raw] into a path like `/Physics/Week 3`.
  ///
  /// Returns null for `.` or `..` segments and for NUL characters.
  /// Backslashes count as separators, and repeated or trailing slashes
  /// are dropped.
  static String? normalisePath(String raw) {
    if (raw.contains('\u0000')) return null;
    final segments = <String>[];
    for (final segment in raw.replaceAll('\\', '/').split('/')) {
      if (segment.isEmpty) continue;
      if (segment == '.' || segment == '..') return null;
      segments.add(segment);
    }
    return '/${segments.join('/')}';
  }

  /// [path] without a note extension.
  static String stripNoteExtension(String path) {
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      if (path.endsWith(extension)) {
        return path.substring(0, path.length - extension.length);
      }
    }
    return path;
  }

  /// The folder containing [path], e.g. `/Physics` for `/Physics/Week 3`.
  static String folderOf(String path) {
    final index = path.lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }

  /// Whether the normalised [path] is a note or folder the connection may see.
  bool allows(String path) {
    if (TrashManager.isTrashPath(path) || Editor.isReservedPath(path)) {
      return false;
    }
    if (allowAll) return true;
    return folders.any((folder) => isWithin(path, folder));
  }

  /// Whether [path] is [folder] itself or lies inside it.
  static bool isWithin(String path, String folder) =>
      path == folder || path.startsWith(folder == '/' ? '/' : '$folder/');
}
