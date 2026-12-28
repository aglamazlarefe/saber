/// What a file is used for. Every file belongs to exactly one category.
enum StorageCategory {
  /// The handwriting files, `X.sbn2` or `X.sbn`.
  notes,

  /// Images and PDFs in notes, `X.sbn2.0`.
  assets,

  /// Preview images, `X.sbn2.p`.
  covers,

  trash,
  temporary,

  /// Backups made by the app. Only their size is shown.
  backups,

  /// Files in the notes folder which weren't made by the app.
  other,
}

/// A note with the size of all of its files.
class const StoredNote({
  /// The path without its extension, e.g. `/folder/note`.
  required final String path,
  required final int size,
  required final DateTime modified,
}) {
  String get name => path.substring(path.lastIndexOf('/') + 1);

  /// The folder without slashes around it, empty for the main folder.
  String get folder {
    final end = path.lastIndexOf('/');
    return end <= 0 ? '' : path.substring(1, end);
  }
}

enum CleanupKind {
  /// A cover without a note. It is deleted.
  covers,

  /// Files left in a temporary folder of the app. They are deleted.
  temporary,

  /// Images and PDFs without a note, which could be all that is left of it.
  /// They are only moved to the trash.
  parts,
}

/// Something which seemed unused during the scan.
/// It has to be checked again before it is cleaned up.
class const CleanupItem({
  required final CleanupKind kind,

  /// The note these files belonged to, e.g. `/folder/note`,
  /// or the absolute path for [CleanupKind.temporary].
  required final String path,

  /// The files relative to the documents directory,
  /// empty for [CleanupKind.temporary].
  final List<String> files = const [],
  required final int size,
});

/// The result of a scan.
class const StorageReport({
  /// The documents directory which was scanned.
  required final String root,
  required final Map<StorageCategory, int> sizes,

  /// The largest notes first.
  required final List<StoredNote> notes,
  required final List<CleanupItem> cleanup,

  /// Whether some files or folders couldn't be read.
  required final bool incomplete,
}) {
  int sizeOf(StorageCategory category) => sizes[category] ?? 0;

  int get total => sizes.values.fold(0, (sum, size) => sum + size);

  Iterable<CleanupItem> cleanupOf(CleanupKind kind) =>
      cleanup.where((item) => item.kind == kind);
}

/// What a clean-up has done.
class CleanupResult {
  final deleted = <CleanupItem>[];
  final movedToTrash = <CleanupItem>[];

  /// Items which turned out to be in use, or changed since the scan.
  final skipped = <CleanupItem>[];
  final failed = <CleanupItem>[];

  /// Excludes [movedToTrash], which still takes up space.
  var freedBytes = 0;
}
