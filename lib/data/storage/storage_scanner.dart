import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/data/storage/storage_cleaner.dart';
import 'package:saber/data/storage/storage_files.dart';
import 'package:saber/data/storage/storage_report.dart';
import 'package:saber/pages/editor/editor.dart';

/// Measures the files of the app in another isolate, without changing any.
class StorageScanner {
  new({this.now});

  /// Only set by tests, since files can't be given an old creation time.
  final DateTime? now;

  /// The number of files found so far.
  final progress = ValueNotifier(0);

  Isolate? _isolate;
  ReceivePort? _port;
  var _cancelled = false;

  static Future<Directory> backupsDirectory() async => Directory(
    p.join((await getApplicationDocumentsDirectory()).path, 'SaberBackups'),
  );

  /// Returns null if it was cancelled.
  Future<StorageReport?> run() async {
    final request = _ScanRequest(
      root: FileManager.documentsDirectory,
      temp: (await getTemporaryDirectory()).path,
      // Elsewhere, this folder is shared with other apps
      ownsTemp: Platform.isAndroid || Platform.isIOS,
      backups: (await backupsDirectory()).path,
      now: now ?? DateTime.now(),
      processId: pid,
    );
    if (_cancelled) return null;

    final port = _port = ReceivePort();
    final result = Completer<StorageReport?>();
    port.listen(
      (message) {
        switch (message) {
          case final int files:
            progress.value = files;
          case final StorageReport report:
            result.complete(report);
          case [final Object error, final Object? stack]:
            // An uncaught error in the isolate
            if (!result.isCompleted) {
              result.completeError(
                RemoteError('$error', '$stack'),
                StackTrace.current,
              );
            }
        }
      },
      onDone: () {
        if (!result.isCompleted) result.complete(null);
      },
    );
    try {
      _isolate = await Isolate.spawn(_scanInIsolate, (
        request,
        port.sendPort,
      ), onError: port.sendPort);
      if (_cancelled) _isolate?.kill(priority: Isolate.immediate);
      final report = await result.future;
      if (report == null || _cancelled) return null;
      return await StorageCleaner.withoutUsedItems(report);
    } finally {
      port.close();
    }
  }

  /// Stops the scan. The scanner can't be used again.
  void cancel() {
    _cancelled = true;
    _isolate?.kill(priority: Isolate.immediate);
    _port?.close();
  }

  static void _scanInIsolate((_ScanRequest, SendPort) message) {
    final (request, port) = message;
    port.send(_Scan(request, port.send).run());
  }
}

class const _ScanRequest({
  required final String root,
  required final String temp,
  required final bool ownsTemp,
  required final String backups,
  required final DateTime now,
  required final int processId,
});

class _NoteFiles(final String path) {
  var hasMain = false;
  var size = 0;
  DateTime? modified;
  final assets = <String>[];
  final covers = <String>[];
  final stats = <String, FileStat>{};
}

class _Scan(final _ScanRequest request, final void Function(int) onProgress) {
  final sizes = <StorageCategory, int>{};
  final notes = <StoredNote>[];
  final cleanup = <CleanupItem>[];
  var files = 0;
  var incomplete = false;

  StorageReport run() {
    _scanNotesFolder(Directory(request.root), '');
    _add(.trash, _sizeOf(Directory('${request.root}${TrashManager.rootPath}')));
    _add(.backups, _sizeOf(Directory(request.backups)));
    _add(.other, _sizeOf(Directory('${request.root}/$flashcardsFolder')));
    _scanTemporary();
    _findTrashLeftovers();
    notes.sort((a, b) {
      final bySize = b.size.compareTo(a.size);
      return bySize != 0 ? bySize : a.path.compareTo(b.path);
    });
    return StorageReport(
      root: request.root,
      sizes: sizes,
      notes: notes,
      cleanup: cleanup,
      incomplete: incomplete,
    );
  }

  void _add(StorageCategory category, int size) =>
      sizes[category] = (sizes[category] ?? 0) + size;

  List<FileSystemEntity> _list(Directory directory) {
    if (!directory.existsSync()) return const [];
    try {
      return directory.listSync(followLinks: false);
    } on FileSystemException {
      incomplete = true;
      return const [];
    }
  }

  FileStat? _stat(File file) {
    if (++files % 100 == 0) onProgress(files);
    final stat = file.statSync();
    if (stat.type == FileSystemEntityType.file) return stat;
    // e.g. deleted during the scan
    return null;
  }

  int _sizeOf(Directory directory) {
    var size = 0;
    for (final entity in _list(directory)) {
      if (entity is Directory) {
        size += _sizeOf(entity);
      } else if (entity is File) {
        size += _stat(entity)?.size ?? 0;
      }
    }
    return size;
  }

  /// [relative] is empty for the root, otherwise it starts with a slash.
  void _scanNotesFolder(Directory directory, String relative) {
    final groups = <String, _NoteFiles>{};
    final unknownNames = <String>[];

    for (final entity in _list(directory)) {
      final name = p.basename(entity.path);
      final path = '$relative/$name';
      if (entity is Directory) {
        if (TrashManager.isTrashPath(path)) continue;
        if (p.equals(entity.path, request.backups)) continue;
        _scanNotesFolder(entity, path);
        continue;
      }

      final parsed = NoteFileName.parse(name);
      if (parsed == null || entity is! File) {
        // A link might lead to the main file of a note
        unknownNames.add(name.toLowerCase());
        if (entity is File) _add(.other, _stat(entity)?.size ?? 0);
        continue;
      }
      final stat = _stat(entity);
      final group = groups[parsed.note.toLowerCase()] ??= _NoteFiles(
        '$relative/${parsed.note}',
      );
      switch (parsed.type) {
        case .main:
          group.hasMain = true;
          if (stat == null) break;
          _add(.notes, stat.size);
          final modified = group.modified;
          if (modified == null || stat.modified.isAfter(modified)) {
            group.modified = stat.modified;
          }
        case .asset:
          group.assets.add(path);
          _add(.assets, stat?.size ?? 0);
        case .cover:
          group.covers.add(path);
          _add(.covers, stat?.size ?? 0);
      }
      group.size += stat?.size ?? 0;
      if (stat != null) group.stats[path] = stat;
    }

    for (final MapEntry(:key, value: group) in groups.entries) {
      if (Editor.isReservedPath(group.path)) continue;
      if (group.hasMain) {
        final modified = group.modified;
        if (modified == null) continue;
        notes.add(
          StoredNote(path: group.path, size: group.size, modified: modified),
        );
        continue;
      }
      if (unknownNames.any((name) => name.startsWith('$key.'))) continue;

      final paths = [...group.assets, ...group.covers];
      final isOld = paths.every((path) {
        final stat = group.stats[path];
        return stat != null && isOlderThan(stat, orphanAge, request.now);
      });
      if (!isOld) continue;
      cleanup.add(
        CleanupItem(
          // A cover helps to recognise the other parts, so it stays with them
          kind: group.assets.isEmpty ? .covers : .parts,
          path: group.path,
          files: paths,
          size: group.size,
        ),
      );
    }
  }

  void _scanTemporary() {
    if (request.ownsTemp) _add(.temporary, _sizeOf(Directory(request.temp)));
    for (final name in temporaryFolders) {
      final folder = Directory(p.join(request.temp, name));
      if (FileSystemEntity.isLinkSync(folder.path)) continue;
      if (!request.ownsTemp) _add(.temporary, _sizeOf(folder));
      for (final entity in _list(folder)) {
        final size = unusedTemporarySize(
          entity.path,
          temp: request.temp,
          now: request.now,
          processId: request.processId,
        );
        if (size == null) continue;
        cleanup.add(
          CleanupItem(kind: .temporary, path: entity.path, size: size),
        );
      }
    }
  }

  void _findTrashLeftovers() {
    final trash = Directory('${request.root}${TrashManager.rootPath}');
    for (final item in _list(trash)) {
      if (item is! Directory) continue;
      final path = '${item.path}/$trashLeftoverName';
      final size = unusedTrashLeftoverSize(
        path,
        root: request.root,
        now: request.now,
      );
      if (size == null) continue;
      cleanup.add(CleanupItem(kind: .temporary, path: path, size: size));
    }
  }
}
