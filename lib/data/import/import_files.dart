import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/pages/editor/editor.dart';

enum ImportFileType { pdf, word, note, unsupported }

/// A file that was picked by the user, or found in a picked folder.
class const ImportFile({
  /// The file name including its extension, as reported by its provider.
  required final String name,

  /// A path, or a `content://` URI on Android.
  required final String location,

  /// The names of the folders between the picked folder and this file.
  final List<String> folder = const [],

  /// The images and PDFs of a `.sbn2` file, and its preview.
  /// The keys are what follows the note's file name, e.g. "0" or "p".
  final Map<String, ImportFile> assets = const {},

  /// Whether this is a copy that the app may delete.
  final bool isTemporary = false,
}) {
  /// The extension in lowercase, e.g. ".pdf".
  String get extension => p.extension(name).toLowerCase();

  String get nameWithoutExtension => p.basenameWithoutExtension(name);

  ImportFileType get type => switch (extension) {
    '.pdf' when Editor.canRasterPdf => .pdf,
    '.doc' || '.docx'
        when Editor.canRasterPdf && WordConverter.instance.isSupported =>
      .word,
    '.sbn2' || '.sbn' || '.sba' => .note,
    _ => .unsupported,
  };

  /// Whether the names given by the provider can't point to another folder.
  bool get isSafe => isSafeName(name) && folder.every(isSafeName);

  static bool isSafeName(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains(RegExp(r'[/\\\x00-\x1F]'));
}

/// Turns [name] into a name that a note or folder can have on any platform.
String cleanNoteName(String name) {
  name = name
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  // Leaves space for a suffix and extension in the usual limit of 255 bytes
  final buffer = StringBuffer();
  var length = 0;
  for (final rune in name.trim().runes) {
    final char = String.fromCharCode(rune);
    length += utf8.encode(char).length;
    if (length > 200) break;
    buffer.write(char);
  }
  name = buffer.toString().replaceFirst(RegExp(r'[. ]+$'), '');

  final reserved = RegExp(
    r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\..*)?$',
    caseSensitive: false,
  );
  if (name.isEmpty ||
      reserved.hasMatch(name) ||
      TrashManager.isReservedName(name) ||
      Editor.isReservedPath('/$name')) {
    return 'Note $name'.trim();
  }
  return name;
}

/// The files that the user picked.
class const PickedFiles({
  required final List<ImportFile> files,

  /// The name of the picked folder, or null if files were picked.
  final String? folderName,

  /// Whether the folder has more files than can be listed.
  final bool isTruncated = false,
}) {
  /// Attaches the assets in [files] to their notes.
  factory withAssets(
    List<ImportFile> files, {
    String? folderName,
    bool isTruncated = false,
  }) {
    String keyOf(ImportFile file, String name) =>
        [...file.folder, name].join('/');

    final assets = <String, Map<String, ImportFile>>{};
    final others = <ImportFile>[];
    for (final file in files) {
      if (FileManager.assetFileRegex.hasMatch(file.name)) {
        final dot = file.name.lastIndexOf('.');
        final note = keyOf(file, file.name.substring(0, dot));
        (assets[note] ??= {})[file.name.substring(dot + 1)] = file;
      } else {
        others.add(file);
      }
    }

    return PickedFiles(
      folderName: folderName,
      isTruncated: isTruncated,
      files: [
        for (final file in others)
          if (assets[keyOf(file, file.name)] case final assets?)
            ImportFile(
              name: file.name,
              location: file.location,
              folder: file.folder,
              isTemporary: file.isTemporary,
              assets: assets,
            )
          else
            file,
      ],
    );
  }
}

/// Lets the user pick files or folders, and reads them.
///
/// Folders picked on Android are only readable through the Storage Access
/// Framework, see FolderImportChannel.kt.
abstract class ImportPicker {
  static final log = Logger('ImportPicker');

  static const channel = MethodChannel('com.adilhanney.saber/folder_import');

  /// More files than this aren't listed.
  static const maxFiles = 2000;

  /// How many folders deep to look for files.
  static const _maxDepth = 12;

  static bool get canPickFolder => !Platform.isIOS;

  /// Returns null if the user picked nothing.
  static Future<PickedFiles?> pickFiles() async {
    // Android can't filter reliably by these extensions
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return null;
    return PickedFiles.withAssets([
      for (final file in files)
        ImportFile(
          name: file.name,
          location: file.path ?? file.uri.toString(),
          isTemporary: Platform.isAndroid || Platform.isIOS,
        ),
    ]);
  }

  /// Returns the picked folder, or null if the user picked nothing.
  static Future<Uri?> pickFolder() => FilePicker.pickDirectory();

  /// Lists the files in [folder] and its subfolders.
  static Future<PickedFiles> listFolder(Uri folder) async {
    if (folder.scheme != 'content') {
      return listDirectory(Directory(folder.toFilePath()));
    }

    final result = await channel.invokeMapMethod<String, Object?>('list', {
      'uri': folder.toString(),
      'maxFiles': maxFiles,
      'maxDepth': _maxDepth,
    });
    return PickedFiles.withAssets(
      [
        for (final file in result!['files']! as List)
          if (file case {
            'name': final String name,
            'uri': final String uri,
            'folder': final List folder,
          })
            ImportFile(
              name: name,
              location: uri,
              folder: folder.cast<String>(),
            ),
      ],
      folderName: result['name'] as String?,
      isTruncated: result['truncated'] == true,
    );
  }

  static Future<PickedFiles> listDirectory(Directory root) async {
    final files = <ImportFile>[];
    var isTruncated = false;

    Future<void> list(Directory directory, List<String> folder) async {
      try {
        await for (final entity in directory.list(followLinks: false)) {
          final name = p.basename(entity.path);
          if (name.startsWith('.')) continue;
          if (entity is Directory) {
            if (folder.length < _maxDepth)
              await list(entity, [...folder, name]);
          } else if (entity is File) {
            if (files.length >= maxFiles) isTruncated = true;
            if (isTruncated) return;
            files.add(
              ImportFile(name: name, location: entity.path, folder: folder),
            );
          }
        }
      } on FileSystemException catch (e, st) {
        log.warning('Failed to list a folder', e, st);
      }
    }

    await list(root, const []);
    return PickedFiles.withAssets(
      files,
      folderName: p.basename(root.path),
      isTruncated: isTruncated,
    );
  }

  /// Returns the path of [file], copying it to [copyPath] if it has none.
  static Future<String> fetch(ImportFile file, String copyPath) async {
    if (!file.location.startsWith('content://')) {
      if (File(file.location).existsSync()) return file.location;
      throw FileSystemException('The file is missing', file.location);
    }
    await Directory(p.dirname(copyPath)).create(recursive: true);
    await channel.invokeMethod<void>('copy', {
      'uri': file.location,
      'output': copyPath,
    });
    return copyPath;
  }

  /// Stops [listFolder] or [fetch], which then throw.
  static Future<void> cancel() async {
    if (!Platform.isAndroid) return;
    await channel.invokeMethod<void>('cancel');
  }

  /// Deletes the copies that the file picker made of [files].
  static Future<void> deleteTemporary(Iterable<ImportFile> files) async {
    for (final file in files) {
      await deleteTemporary(file.assets.values);
      if (!file.isTemporary || file.location.startsWith('content://')) continue;
      try {
        await File(file.location).delete();
        // The picker puts each file in its own folder
        await File(file.location).parent.delete();
      } on FileSystemException catch (e) {
        log.fine('Failed to delete a picked file: $e');
      }
    }
  }
}
