import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/pages/editor/editor.dart';

final _log = Logger('writeNewNote');

/// Writes a new note at [path] (without its extension), or at a similar path
/// if a note is already there. Returns the path that was used.
///
/// Assets are read and written one at a time, and the note itself is written
/// last, so it doesn't appear before it is complete.
/// If anything fails, the files written so far are deleted.
///
/// [checkCancelled] may throw to stop between two files.
Future<String> writeNewNote(
  String path, {
  String extension = Editor.extension,
  required Uint8List contents,
  required int numAssets,
  required Future<List<int>> Function(int index) readAsset,
  Uint8List? preview,
  void Function()? checkCancelled,
}) async {
  path = await FileManager.suffixFilePathToMakeItUnique(path);
  final filePath = '$path$extension';
  final written = <String>[];

  Future<void> write(String filePath, List<int> bytes) async {
    checkCancelled?.call();
    written.add(filePath);
    await FileManager.writeFile(filePath, bytes, awaitWrite: true);
  }

  try {
    for (var i = 0; i < numAssets; i++) {
      await write('$filePath.$i', await readAsset(i));
    }
    // left by an older note with this name
    await FileManager.removeUnusedAssets(filePath, numAssets: numAssets);
    if (preview != null) await write('$path${Editor.extension}.p', preview);
    await write(filePath, contents);
    return path;
  } catch (_) {
    for (final filePath in written.reversed) {
      try {
        await FileManager.deleteFile(filePath, alsoDeleteAssets: false);
      } on FileSystemException catch (e, st) {
        _log.warning('Failed to delete an incomplete note', e, st);
      }
    }
    rethrow;
  }
}
