import 'dart:io';

import 'package:logging/logging.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/note_writer.dart';
import 'package:saber/pages/editor/editor.dart';

final _log = Logger('mergeNotes');

/// Thrown if some notes can't be merged safely. Nothing was created.
class const MergeException(
  /// Note paths and why they can't be merged.
  final Map<String, ImportError> reasons,
) implements Exception {
  @override
  String toString() => 'MergeException($reasons)';
}

/// Creates a note at [targetPath], or at a similar path if a note is already
/// there, with the pages of all [notePaths] in order. Returns its path.
///
/// The original notes are only read. The paper style and colors belong to the
/// whole note, so those of the first note are used.
Future<String> mergeNotes(List<String> notePaths, String targetPath) async {
  // A note that was just closed may still be being written
  await EditorState.waitForFinalSaves();
  await EditorState.waitForCovers();

  final notes = <EditorCoreInfo>[];
  final lastPage = EditorPage();
  try {
    final reasons = <String, ImportError>{};
    for (final path in notePaths) {
      try {
        notes.add(await _loadNote(path));
      } on ImportException catch (e) {
        reasons[path] = e.error;
      }
    }
    if (reasons.isNotEmpty) throw MergeException(reasons);

    final pages = <EditorPage>[];
    var nextImageId = 0;
    String? firstNotePath;
    for (final note in notes) {
      // Only the last page of the new note should be left empty
      final numPages = note.pages.length - (note.pages.last.isEmpty ? 1 : 0);
      for (final page in note.pages.take(numPages)) {
        page.updatePageIndex(pages.length);
        for (final image in [?page.backgroundImage, ...page.images]) {
          image.id = nextImageId++;
        }
        pages.add(page);
        firstNotePath ??= note.filePath;
      }
    }
    pages.add(lastPage);

    final merged = notes.first.copyWith(
      filePath: targetPath,
      nextImageId: nextImageId,
      pages: pages,
    );
    final (bson, assets) = merged.saveToBinary(currentPageIndex: 0);
    return await writeNewNote(
      targetPath,
      contents: bson,
      numAssets: assets.length,
      readAsset: assets.getBytes,
      preview: firstNotePath == null
          ? null
          : await FileManager.readFile('$firstNotePath${Editor.extension}.p'),
    );
  } on PathNotFoundException catch (e) {
    // An image or PDF of a note is missing
    for (final path in notePaths) {
      final prefix = FileManager.getFile('$path${Editor.extension}.').path;
      if (e.path?.startsWith(prefix) ?? false) {
        throw MergeException({path: .missingAssets});
      }
    }
    rethrow;
  } finally {
    for (final note in notes) note.dispose();
    lastPage.dispose();
  }
}

Future<EditorCoreInfo> _loadNote(String path) async {
  if (!EditorState.noteFileExists(path)) {
    throw const ImportException(.unreadable);
  }

  final EditorCoreInfo note;
  try {
    note = await EditorCoreInfo.loadFromFilePath(path);
  } catch (e, st) {
    // Only thrown in debug mode
    _log.warning('Failed to load a note: $e', e, st);
    throw const ImportException(.corrupt);
  }

  final ImportError? error;
  if (note.readOnlyReason == .versionTooNew) {
    error = .tooNew;
  } else if (note.readOnly || note.pages.isEmpty) {
    error = .corrupt;
  } else {
    error = null;
  }
  if (error != null) {
    note.dispose();
    throw ImportException(error);
  }
  return note;
}
