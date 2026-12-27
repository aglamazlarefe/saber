import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/pages/editor/editor.dart';

/// Favourite notes, stored as note paths without extensions.
///
/// While a favourite note is in the trash, only the id of its trash item is
/// kept, so a new note with the same name doesn't become a favourite.
class Favourites {
  // disable constructor
  new _();

  static bool contains(String notePath) =>
      stows.favouriteNotes.value.contains(notePath);

  static void set(String notePath, bool favourite) {
    if (contains(notePath) == favourite) return;
    stows.favouriteNotes.value = favourite
        ? [...stows.favouriteNotes.value, notePath]
        : [
            for (final path in stows.favouriteNotes.value)
              if (path != notePath) path,
          ];
  }

  static void toggle(String notePath) => set(notePath, !contains(notePath));

  /// The favourites which still exist.
  static List<String> existing() => [
    for (final path in stows.favouriteNotes.value)
      if (_exists(path)) path,
  ];

  static bool _exists(String notePath) =>
      FileManager.doesFileExist('$notePath${Editor.extension}') ||
      FileManager.doesFileExist('$notePath${Editor.extensionOldJson}');

  /// The note path of a main note file, or null for other files.
  static String? _noteOf(String filePath) {
    final path = filePath.replaceAll('\\', '/');
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      if (path.endsWith(extension)) {
        return path.substring(0, path.length - extension.length);
      }
    }
    return null;
  }

  static void onFileRenamed(String fromPath, String toPath) {
    final from = _noteOf(fromPath), to = _noteOf(toPath);
    if (from == null || to == null || from == to || !contains(from)) return;
    set(to, false);
    stows.favouriteNotes.value = [
      for (final path in stows.favouriteNotes.value)
        if (path == from) to else path,
    ];
  }

  /// Called after a file has been permanently deleted.
  static void onFileDeleted(String filePath) {
    final note = _noteOf(filePath);
    if (note == null || _exists(note)) return;
    set(note, false);
  }

  static void onTrashed(String itemId, String filePath) {
    final note = _noteOf(filePath);
    if (note == null || !contains(note)) return;
    set(note, false);
    stows.trashedFavourites.value = [...stows.trashedFavourites.value, itemId];
  }

  static void onRestored(String itemId, String filePath) {
    final note = _noteOf(filePath);
    if (note != null && stows.trashedFavourites.value.contains(itemId)) {
      set(note, true);
    }
    onTrashItemDeleted(itemId);
  }

  static void onTrashItemDeleted(String itemId) {
    if (!stows.trashedFavourites.value.contains(itemId)) return;
    stows.trashedFavourites.value = [
      for (final id in stows.trashedFavourites.value)
        if (id != itemId) id,
    ];
  }
}
