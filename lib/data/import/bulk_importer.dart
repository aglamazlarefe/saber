import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:bson/bson.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/import/import_plan.dart';
import 'package:saber/data/import/note_writer.dart';
import 'package:saber/data/import/pdf_pages.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/pages/editor/editor.dart';

class const ImportProgress({
  /// The number of files that are finished.
  required final int done,
  required final int total,

  /// The file being added.
  required final String fileName,
});

class const ImportFailure(final ImportFile file, final ImportException reason);

class const ImportSummary({
  /// The paths of the new notes, without extensions.
  required final List<String> added,
  required final List<ImportFailure> failed,
  required final bool wasCancelled,
});

class const _Cancelled() implements Exception;

/// Creates notes from files, without opening them in an editor.
///
/// Only one file is read at a time, and the files are never changed.
class BulkImporter {
  new({required this.jobs, required String? targetFolder})
    : _targetFolder = targetFolder ?? '';

  static final log = Logger('BulkImporter');

  final List<ImportJob> jobs;
  final String _targetFolder;

  late final progress = ValueNotifier(
    ImportProgress(
      done: 0,
      total: jobs.fold(0, (total, job) => total + job.files.length),
      fileName: '',
    ),
  );

  final _failed = <ImportFailure>[];
  var _cancelled = false;
  var _converting = false;

  void _checkCancelled() {
    if (_cancelled) throw const _Cancelled();
  }

  /// Stops [run] soon. Notes that are finished are kept.
  Future<void> cancel() async {
    if (_cancelled) return;
    _cancelled = true;
    try {
      if (_converting) await WordConverter.instance.cancel();
      await ImportPicker.cancel();
    } catch (e, st) {
      log.warning('Failed to cancel: $e', e, st);
    }
  }

  void _reportStart(ImportFile file) {
    progress.value = ImportProgress(
      done: progress.value.done,
      total: progress.value.total,
      fileName: file.name,
    );
  }

  void _reportEnd() {
    progress.value = ImportProgress(
      done: progress.value.done + 1,
      total: progress.value.total,
      fileName: progress.value.fileName,
    );
  }

  void _fail(ImportFile file, Object e, StackTrace st) {
    log.warning('Failed to add a file: $e', e, st);
    _failed.add(ImportFailure(file, ImportException.from(e)));
  }

  Future<ImportSummary> run() async {
    final added = <String>[];
    Directory? temp;
    try {
      final root = await _tempRoot();
      await _deleteOldFiles(root);
      await root.create(recursive: true);
      // The process id is used by [_deleteOldFiles]
      temp = await root.createTemp('$pid-');

      for (final (i, job) in jobs.indexed) {
        if (_cancelled) break;
        final jobDir = Directory(p.join(temp.path, '$i'));
        try {
          final path = await _runJob(job, jobDir);
          if (path != null) added.add(path);
        } on _Cancelled {
          break;
        } catch (e, st) {
          for (final file in job.files) {
            if (_failed.any((failure) => failure.file == file)) continue;
            _fail(file, e, st);
          }
        } finally {
          await _delete(jobDir);
        }
      }
    } catch (e, st) {
      // There's no temporary folder, e.g. because the disk is full
      for (final job in jobs) {
        for (final file in job.files) _fail(file, e, st);
      }
    } finally {
      await _delete(temp);
    }
    return ImportSummary(
      added: added,
      failed: _failed,
      wasCancelled: _cancelled,
    );
  }

  /// Returns the path of the new note, or null if every file failed.
  Future<String?> _runJob(ImportJob job, Directory temp) {
    final path = [_targetFolder, ...job.folder, job.name].join('/');
    return job.files.first.type == .note
        ? _addNote(job.files.single, path, temp)
        : _addDocuments(job.files, path, temp);
  }

  Future<String?> _addDocuments(
    List<ImportFile> files,
    String path,
    Directory temp,
  ) async {
    // Loading a path without a note gives a new one, like in the editor
    path = await FileManager.suffixFilePathToMakeItUnique(path);
    final coreInfo = await EditorCoreInfo.loadFromFilePath(path);
    // the empty page at the end
    coreInfo.pages.add(EditorPage());
    Uint8List? preview;

    try {
      for (final (i, file) in files.indexed) {
        _checkCancelled();
        _reportStart(file);
        try {
          final pdfPath = await _preparePdf(
            file,
            Directory(p.join(temp.path, '$i')),
          );
          _checkCancelled();
          final pdfDocument = await PdfDocument.openFile(
            pdfPath,
            useProgressiveLoading: true,
          );
          try {
            if (pdfDocument.pages.isEmpty) throw const ImportException(.empty);
            // Until then, all pages have the size of the first one
            await pdfDocument.loadPagesProgressively<void>();
            _checkCancelled();
            if (coreInfo.pages.length == 1) {
              preview = await _renderPreview(pdfDocument);
            }
            insertPdfPages(coreInfo, pdfDocument, pdfPath);
          } finally {
            await pdfDocument.dispose();
          }
        } on _Cancelled {
          rethrow;
        } catch (e, st) {
          // e.g. a conversion that was stopped by [cancel]
          _checkCancelled();
          _fail(file, e, st);
        }
        _reportEnd();
      }
      if (coreInfo.pages.length == 1) return null;

      final (bson, assets) = coreInfo.saveToBinary(currentPageIndex: 0);
      return await writeNewNote(
        path,
        contents: bson,
        numAssets: assets.length,
        readAsset: assets.getBytes,
        preview: preview,
        checkCancelled: _checkCancelled,
      );
    } finally {
      coreInfo.dispose();
    }
  }

  Future<Uint8List?> _renderPreview(PdfDocument pdfDocument) async {
    try {
      return await renderPdfPreview(pdfDocument);
    } catch (e, st) {
      // The editor makes a new one when the note is saved
      log.warning('Failed to render a preview: $e', e, st);
      return null;
    }
  }

  /// Returns the path of [file] as a PDF.
  Future<String> _preparePdf(ImportFile file, Directory temp) async {
    final path = await ImportPicker.fetch(
      file,
      p.join(temp.path, 'source${file.extension}'),
    );
    if (file.type != .word) return path;

    _checkCancelled();
    await temp.create(recursive: true);
    final output = p.join(temp.path, 'document.pdf');
    _converting = true;
    try {
      await WordConverter.instance.convertToPdf(path, output);
    } finally {
      _converting = false;
    }
    return output;
  }

  Future<String> _addNote(ImportFile file, String path, Directory temp) async {
    _reportStart(file);
    try {
      final source = await ImportPicker.fetch(
        file,
        p.join(temp.path, 'source${file.extension}'),
      );
      final newPath = file.extension == '.sba'
          ? await _addArchive(source, path)
          : await _addNoteFile(file, source, path, temp);
      _reportEnd();
      return newPath;
    } catch (_) {
      _checkCancelled();
      _reportEnd();
      rethrow;
    }
  }

  Future<String> _addNoteFile(
    ImportFile file,
    String source,
    String path,
    Directory temp,
  ) async {
    Future<Uint8List> readAsset(String key) async {
      final asset = file.assets[key]!;
      final copyPath = p.join(temp.path, 'asset');
      return File(await ImportPicker.fetch(asset, copyPath)).readAsBytes();
    }

    var numAssets = 0;
    while (file.assets.containsKey('$numAssets')) numAssets++;
    final contents = await _checkNote(
      await File(source).readAsBytes(),
      file.extension,
      numAssets,
    );
    return writeNewNote(
      path,
      extension: file.extension,
      contents: contents,
      numAssets: numAssets,
      readAsset: (i) => readAsset('$i'),
      preview: file.assets.containsKey('p') ? await readAsset('p') : null,
      checkCancelled: _checkCancelled,
    );
  }

  Future<String> _addArchive(String source, String path) async {
    final input = InputFileStream(source);
    try {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeStream(input);
      } catch (e) {
        log.warning('Failed to read an archive: $e', e);
        throw const ImportException(.corrupt);
      }
      final main = archive.files
          .where(
            (file) => const [
              Editor.extension,
              Editor.extensionOldJson,
            ].contains(p.extension(file.name).toLowerCase()),
          )
          .firstOrNull;
      if (main == null) throw const ImportException(.corrupt);
      final assets = <int, ArchiveFile>{
        for (final file in archive.files)
          if (file.isFile && file != main)
            ?int.tryParse(file.name.split('.').last): file,
      };
      var numAssets = 0;
      while (assets.containsKey(numAssets)) numAssets++;

      Uint8List read(ArchiveFile file) {
        final output = OutputMemoryStream();
        file.writeContent(output);
        return output.getBytes();
      }

      final extension = p.extension(main.name).toLowerCase();
      final contents = await _checkNote(read(main), extension, numAssets);
      return await writeNewNote(
        path,
        extension: extension,
        contents: contents,
        numAssets: numAssets,
        readAsset: (i) async => read(assets[i]!),
        checkCancelled: _checkCancelled,
      );
    } finally {
      await input.close();
    }
  }

  /// Returns the plain form of a note file.
  /// Throws if it can't be read, or needs more than [numAssets].
  static Future<Uint8List> _checkNote(
    Uint8List contents,
    String extension,
    int numAssets,
  ) async {
    final int needed;
    try {
      if (NoteCompression.isCompressed(contents)) {
        contents = await _decodeInIsolate(contents);
      }
      needed = await Isolate.run(() => countNoteAssets(contents, extension));
    } catch (e) {
      log.warning('Failed to read a note: $e', e);
      throw const ImportException(.corrupt);
    }
    if (needed > numAssets) throw const ImportException(.missingAssets);
    return contents;
  }

  static Future<Uint8List> _decodeInIsolate(Uint8List contents) =>
      Isolate.run(() => NoteCompression.decode(contents));

  /// The number of separate asset files that a note file refers to.
  @visibleForTesting
  static int countNoteAssets(Uint8List contents, String extension) {
    final json = extension == Editor.extension
        ? BsonCodec.deserialize(BsonBinary.from(contents))
        : jsonDecode(utf8.decode(contents));
    // The oldest format is only a list of strokes
    if (json is List) return 0;
    if (json is! Map) throw const FormatException('Not a note');
    // Before version 19, assets were stored in the note
    if (json['a'] != null) return 0;

    var count = 0;
    for (final page in json['z'] as List? ?? const []) {
      if (page is! Map) continue;
      for (final image in [page['b'], ...?(page['i'] as List?)]) {
        if (image case {'a': final int asset}) count = max(count, asset + 1);
      }
    }
    return count;
  }

  static Future<Directory> _tempRoot() async =>
      Directory(p.join((await getTemporaryDirectory()).path, 'bulk_import'));

  /// Deletes files left by previous runs of the app.
  static Future<void> _deleteOldFiles(Directory root) async {
    if (!root.existsSync()) return;
    await for (final entity in root.list()) {
      if (p.basename(entity.path).startsWith('$pid-')) continue;
      await _delete(entity);
    }
  }

  static Future<void> _delete(FileSystemEntity? entity) async {
    try {
      await entity?.delete(recursive: true);
    } on PathNotFoundException {
      // Most jobs don't need any temporary files
    } on FileSystemException catch (e, st) {
      log.warning('Failed to delete temporary files', e, st);
    }
  }
}
