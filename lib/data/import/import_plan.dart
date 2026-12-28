import 'package:saber/data/import/file_grouping.dart';
import 'package:saber/data/import/import_files.dart';

/// How PDF and Word files become notes.
enum ImportMode { separate, groups, single }

/// A file that can be added.
class ImportItem(final ImportFile file) {
  /// Whether the user wants to add this file.
  var selected = true;
}

/// Files that become the pages of one note.
class ImportGroup(var String name, final List<ImportItem> items);

/// A note to create from [files].
class const ImportJob({
  required final String name,

  /// Folders inside the target folder.
  required final List<String> folder,
  required final List<ImportFile> files,
});

/// The choices of the user about which notes to create from [picked].
class ImportPlan {
  new(this.picked) {
    final files = picked.files.toList()
      ..sort((a, b) {
        final folders = compareNames(a.folder.join('/'), b.folder.join('/'));
        return folders != 0 ? folders : compareNames(a.name, b.name);
      });
    for (final file in files) {
      if (!file.isSafe || file.type == .unsupported) {
        skipped.add(file);
      } else if (file.type == .note) {
        notes.add(ImportItem(file));
      } else {
        documents.add(ImportItem(file));
      }
    }

    // Files in different folders are less likely to belong together
    final folders = <String, List<ImportItem>>{};
    for (final item in documents) {
      folders.putIfAbsent(item.file.folder.join('/'), () => []).add(item);
    }
    for (final items in folders.values) {
      final names = [for (final item in items) item.file.name];
      for (final group in suggestGroups(names)) {
        groups.add(
          ImportGroup(group.name, [for (final i in group.files) items[i]]),
        );
      }
    }
    mode = groups.isEmpty ? .separate : .groups;

    single = ImportGroup(
      groups.length == 1 && groups.single.items.length == documents.length
          ? groups.single.name
          : picked.folderName ??
                documents.firstOrNull?.file.nameWithoutExtension ??
                '',
      documents.toList()
        ..sort((a, b) => compareForMerging(a.file.name, b.file.name)),
    );
  }

  final PickedFiles picked;

  /// PDF and Word files, to which [mode] applies.
  final documents = <ImportItem>[];

  /// Saber notes, which are always added separately.
  final notes = <ImportItem>[];

  /// Files that can't be added.
  final skipped = <ImportFile>[];

  late ImportMode mode;
  var keepSubfolders = true;

  /// Used if [mode] is [ImportMode.groups].
  /// Documents that aren't in a group become separate notes.
  final groups = <ImportGroup>[];

  /// All [documents], used if [mode] is [ImportMode.single].
  late final ImportGroup single;

  bool get hasSubfolders => picked.files.any((file) => file.folder.isNotEmpty);

  /// The documents that don't become part of a group.
  List<ImportItem> get separateDocuments => switch (mode) {
    .separate => documents,
    .single => const [],
    .groups => [
      for (final item in documents)
        if (groupOf(item) == null) item,
    ],
  };

  ImportGroup? groupOf(ImportItem item) =>
      groups.where((group) => group.items.contains(item)).firstOrNull;

  /// Moves [item] to the end of [target], or out of its group if null.
  void moveTo(ImportItem item, ImportGroup? target) {
    final source = groupOf(item);
    if (source == target) return;
    target?.items.add(item);
    if (source == null) return;
    source.items.remove(item);
    if (source.items.isEmpty) groups.remove(source);
  }

  void moveToNewGroup(ImportItem item) {
    final group = ImportGroup(item.file.nameWithoutExtension, []);
    groups.add(group);
    moveTo(item, group);
  }

  List<ImportItem> get _items => [...documents, ...notes];

  /// The files that the user doesn't want to add.
  List<ImportFile> get unselected => [
    for (final item in _items)
      if (!item.selected) item.file,
  ];

  /// The notes to create, in the order that they're shown.
  List<ImportJob> buildJobs() {
    final jobs = <ImportJob>[];
    void add(String name, List<ImportItem> items, {bool inRoot = false}) {
      final files = [
        for (final item in items)
          if (item.selected) item.file,
      ];
      if (files.isEmpty) return;
      name = name.trim();
      jobs.add(
        ImportJob(
          name: cleanNoteName(
            name.isEmpty ? files.first.nameWithoutExtension : name,
          ),
          folder: [
            if (keepSubfolders && !inRoot)
              for (final folder in files.first.folder) cleanNoteName(folder),
          ],
          files: files,
        ),
      );
    }

    if (mode == .single) add(single.name, single.items, inRoot: true);
    if (mode == .groups) {
      for (final group in groups) add(group.name, group.items);
    }
    for (final item in [...separateDocuments, ...notes]) {
      add(item.file.nameWithoutExtension, [item]);
    }
    return jobs;
  }
}
