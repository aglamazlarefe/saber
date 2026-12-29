import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

/// What a restore has done. Notes are paths without extensions or a leading
/// slash. Decks of flashcards are listed as well, see
/// [BackupRestorer.deckLabel].
class RestoreReport {
  /// Notes which didn't exist.
  final restored = <String>[];

  /// Notes which were restored next to a different one, to their new paths.
  final renamed = <String, String>{};

  /// Notes which already exist with the same contents.
  final identical = <String>[];

  final failed = <String, BackupErrorKind>{};
}

/// Restores notes from backups, without ever replacing an existing file.
class BackupRestorer {
  new(this.manager);

  final BackupManager manager;

  static final log = Logger('BackupRestorer');

  /// Restores [notes] and [decks] from the backup at [zip].
  ///
  /// Each note is unpacked and checked before anything is added to the notes
  /// folder. A note which fails doesn't affect the others.
  /// Returns null if a backup or another restore is running.
  Future<RestoreReport?> restore(
    File zip,
    List<BackupNote> notes, {
    List<BackupEntry> decks = const [],
    BackupLimits limits = const BackupLimits(),
  }) => manager.exclusively((workFolder, _) async {
    final report = RestoreReport();
    final names = _FolderNames();
    var remainingBytes = limits.maxTotalBytes;
    var outOfSpace = false;

    for (final (index, note) in notes.indexed) {
      manager.progress.value = (phase: .restoring, value: index / notes.length);
      if (outOfSpace) {
        report.failed[note.path] = .noSpace;
        continue;
      }
      final folder = Directory('${workFolder.path}/$index');
      try {
        await folder.create();
        final unpacked = await runInIsolate(
          _unpackNote,
          UnpackNoteRequest(
            zip: zip.path,
            note: note,
            targetFolder: folder.path,
            existing: names.variantsOf(note),
            remainingBytes: remainingBytes,
            limits: limits,
          ),
        );
        remainingBytes -= unpacked.size;
        if (unpacked.identicalTo != null) {
          report.identical.add(note.path);
          continue;
        }

        final target = names.freePathFor(note);
        await _addNote(note, unpacked.files, target);
        names.add(target, note);
        if (target == '/${note.path}') {
          report.restored.add(note.path);
        } else {
          report.renamed[note.path] = target.substring(1);
        }
      } catch (e, st) {
        log.severe('Failed to restore ${note.main}: $e', e, st);
        final kind = BackupManager.errorKindOf(e);
        report.failed[note.path] = kind;
        outOfSpace = kind == .noSpace;
      } finally {
        if (folder.existsSync()) await folder.delete(recursive: true);
      }
    }

    if (decks.isNotEmpty) {
      final folder = Directory('${workFolder.path}/decks');
      for (final deck in decks) {
        var label = deckLabel(deck.name);
        try {
          await folder.create();
          final unpacked = await runInIsolate(
            _unpackNote,
            UnpackNoteRequest(
              zip: zip.path,
              note: BackupNote(main: deck.name, entries: [deck]),
              targetFolder: folder.path,
              existing: const [],
              remainingBytes: remainingBytes,
              limits: limits,
            ),
          );
          remainingBytes -= unpacked.size;
          final (:name, :result) = await FlashcardStore.instance.addFromBackup(
            deckIdOf(deck.name)!,
            await File(unpacked.files.single).readAsBytes(),
          );
          label = deckLabel(name);
          switch (result) {
            case .added:
              report.restored.add(label);
            case .copied:
              report.renamed[label] = t.flashcards.restoredAsCopy;
            case .identical:
              report.identical.add(label);
          }
        } catch (e, st) {
          log.severe('Failed to restore ${deck.name}: $e', e, st);
          report.failed[label] = BackupManager.errorKindOf(e);
        } finally {
          if (folder.existsSync()) await folder.delete(recursive: true);
        }
      }
    }
    return report;
  });

  static String deckLabel(String name) => '${t.flashcards.title}: $name';

  /// Adds the assets first and the main file last, as only the main file makes
  /// it a note. If anything fails, the added files are removed again.
  static Future<void> _addNote(
    BackupNote note,
    List<String> files,
    String target,
  ) async {
    final added = <String>[];
    try {
      for (final (index, entry) in note.entries.indexed.toList().reversed) {
        final suffix = entry.name.substring(note.path.length);
        final path = '$target$suffix';
        await debugBeforeAdd?.call(path);
        await FileManager.addFile(File(files[index]), path);
        added.add(path);
      }
    } catch (_) {
      for (final path in added.reversed) {
        try {
          await FileManager.deleteFile(path, alsoDeleteAssets: false);
        } catch (e, st) {
          log.severe('Failed to remove $path', e, st);
        }
      }
      rethrow;
    }
  }

  /// Called before each file is added, so tests can simulate failures.
  @visibleForTesting
  static Future<void> Function(String path)? debugBeforeAdd;
}

Future<UnpackedNote> _unpackNote(
  UnpackNoteRequest request,
  void Function(double) _,
) async => unpackNote(request);

/// Knows which note names are taken, ignoring case, as some file systems do.
class _FolderNames {
  /// Folder paths (with a trailing slash) to lowercase base names of notes
  /// to the names of their main files.
  final _folders = <String, Map<String, Set<String>>>{};

  static (String folder, String base) _split(String path) {
    final slash = path.lastIndexOf('/') + 1;
    return (path.substring(0, slash), path.substring(slash));
  }

  Map<String, Set<String>> _names(String folder) =>
      _folders.putIfAbsent(folder, () {
        final names = <String, Set<String>>{};
        final directory = Directory(FileManager.documentsDirectory + folder);
        if (!directory.existsSync()) return names;
        for (final entity in directory.listSync()) {
          final path = entity.path.replaceAll('\\', '/');
          final name = path.substring(path.lastIndexOf('/') + 1);
          // Assets and previews left behind without a note count as well
          final main = name.replaceFirst(RegExp(r'\.(\d+|p)$'), '');
          for (final file in {name, main}) {
            if (!_isMain(file)) continue;
            final base = file.substring(0, file.lastIndexOf('.'));
            final mains = names[base.toLowerCase()] ??= {};
            if (file == name && entity is File) mains.add(name);
          }
        }
        return names;
      });

  static bool _isMain(String name) =>
      name.endsWith(Editor.extension) || name.endsWith(Editor.extensionOldJson);

  /// The names [note] may have been given by this or an earlier restore.
  Iterable<String> _candidates(BackupNote note) sync* {
    final path = '/${note.path}';
    yield path;
    // A copy of the whiteboard would be hidden, so it becomes a normal note
    final base = Editor.isReservedPath(path)
        ? '/${t.home.titles.whiteboard}'
        : path;
    if (base != path) yield base;
    for (var i = 2; true; i++) {
      yield '$base ($i)';
    }
  }

  bool _isTaken(String path) {
    final (folder, base) = _split(path);
    return _names(folder).containsKey(base.toLowerCase()) ||
        FileManager.doesFileExist(path + Editor.extension) ||
        FileManager.doesFileExist(path + Editor.extensionOldJson);
  }

  /// The existing notes which could be a copy of [note].
  List<String> variantsOf(BackupNote note) => [
    for (final path in _candidates(note).takeWhile(_isTaken))
      if (_names(_split(path).$1)[_split(path).$2.toLowerCase()]
          case final mains?)
        for (final main in mains)
          if (main.endsWith(note.extension))
            '${FileManager.documentsDirectory}${_split(path).$1}$main',
  ];

  /// Where [note] can be restored to, without its extension.
  String freePathFor(BackupNote note) => _candidates(note).firstWhere(
    // A new note which is open may not have been saved yet
    (path) => !_isTaken(path) && !OpenNotes.instance.contains(path),
  );

  void add(String path, BackupNote note) {
    final (folder, base) = _split(path);
    (_names(folder)[base.toLowerCase()] ??= {}).add('$base${note.extension}');
  }
}
