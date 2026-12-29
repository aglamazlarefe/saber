/// Reads and writes backup ZIPs. Free of Flutter, as it runs in an isolate.
///
/// Files are always streamed, so memory use doesn't depend on their size.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:saber/data/backup/backup_policy.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';

typedef BackupProgressCallback = void Function(double progress);

const _chunkSize = 256 * 1024;

/// Operating system error codes for a full disk (POSIX and Windows).
const _noSpaceCodes = {28, 112, 122};

bool isOutOfSpace(Object error) =>
    error is FileSystemException &&
    _noSpaceCodes.contains(error.osError?.errorCode);

/// A file of a note on disk, and what tells whether it has changed.
class NoteFileStat {
  const new({
    required this.name,
    required this.size,
    required this.modifiedMillis,
    int? plainSize,
  }) : plainSize = plainSize ?? size;

  /// The path relative to the notes folder, e.g. `folder/note.sbn2.0`.
  final String name;
  final int size;
  final int modifiedMillis;

  /// The size before the note was compressed, or [size] if it isn't.
  final int plainSize;

  @override
  bool operator ==(Object other) =>
      other is NoteFileStat &&
      other.name == name &&
      other.size == size &&
      other.modifiedMillis == modifiedMillis;

  @override
  int get hashCode => Object.hash(name, size, modifiedMillis);
}

/// The notes found in the notes folder.
class NoteScan {
  const new({
    required this.notes,
    required this.decks,
    required this.unreadableFolders,
  });

  /// The main file of each note to the sorted asset numbers.
  final Map<String, List<int>> notes;

  /// The files with flashcards.
  final List<String> decks;
  final List<String> unreadableFolders;
}

/// Finds all notes in [root], except those in the trash.
NoteScan scanNotes(String root) {
  final mains = <String>{};
  final assets = <String, List<int>>{};
  final decks = <String>[];
  final unreadable = <String>[];
  final visited = <String>{};

  final folders = <String>[''];
  while (folders.isNotEmpty) {
    final folder = folders.removeLast();
    final directory = Directory(folder.isEmpty ? root : '$root/$folder');
    final List<FileSystemEntity> children;
    try {
      // Linked folders are followed, as in the app, but only once
      if (!visited.add(directory.resolveSymbolicLinksSync())) continue;
      children = directory.listSync();
    } on FileSystemException {
      unreadable.add(folder);
      continue;
    }
    for (final child in children) {
      final path = child.path.replaceAll('\\', '/');
      final baseName = path.substring(path.lastIndexOf('/') + 1);
      final name = folder.isEmpty ? baseName : '$folder/$baseName';
      if (child is Directory) {
        if (folder.isEmpty && baseName.toLowerCase() == backupExcludedFolder) {
          continue;
        }
        folders.add(name);
      } else if (child is File) {
        switch (parseNoteFile(name)) {
          case null:
            if (deckIdOf(name) != null) decks.add(name);
          case (:final main, asset: null):
            mains.add(main);
          case (:final main, :final int asset):
            (assets[main] ??= []).add(asset);
        }
      }
    }
  }

  return NoteScan(
    notes: {
      for (final main in mains.toList()..sort())
        main: (assets[main] ?? [])..sort(),
    },
    decks: decks..sort(),
    unreadableFolders: unreadable,
  );
}

/// The current files of a note: its main file, the [knownAssets] that still
/// exist, and any assets added after them. Null if there's no main file.
List<NoteFileStat>? statNote(String root, String main, List<int> knownAssets) {
  NoteFileStat? stat(String name, {bool isMain = false}) {
    final stat = FileStat.statSync('$root/$name');
    if (stat.type != FileSystemEntityType.file) return null;
    return NoteFileStat(
      name: name,
      size: stat.size,
      modifiedMillis: stat.modified.millisecondsSinceEpoch,
      plainSize: isMain
          ? NoteCompression.plainSizeSync('$root/$name', stat.size)
          : null,
    );
  }

  final mainStat = stat(main, isMain: true);
  if (mainStat == null) return null;

  final files = [mainStat];
  var next = 0;
  for (final asset in knownAssets) {
    if (stat('$main.$asset') case final file?) files.add(file);
    if (asset >= next) next = asset + 1;
  }
  while (true) {
    final file = stat('$main.${next++}');
    if (file == null) break;
    files.add(file);
  }
  return files;
}

/// Doesn't change if a note is only compressed, as that isn't worth a backup.
String _fingerprint(Iterable<NoteFileStat> files) {
  final lines = [
    for (final file in files)
      '${file.name}\u0000${file.plainSize}\u0000${file.modifiedMillis}',
  ]..sort();
  return sha256.convert(utf8.encode(lines.join('\n'))).toString();
}

/// Identifies the state of all notes, to tell whether anything has changed.
({String fingerprint, int noteCount}) fingerprintNotes(String root) {
  if (!Directory(root).existsSync()) {
    throw BackupException(.folderUnavailable, root);
  }
  final scan = scanNotes(root);
  if (scan.notes.isEmpty && scan.unreadableFolders.isNotEmpty) {
    throw BackupException(.folderUnavailable, root);
  }
  return (
    fingerprint: _fingerprint([
      for (final MapEntry(key: main, value: assets) in scan.notes.entries)
        ...?statNote(root, main, assets),
      for (final deck in scan.decks) ...?statNote(root, deck, const []),
    ]),
    noteCount: scan.notes.length,
  );
}

class CreateBackupRequest {
  const new({
    required this.root,
    required this.workFolder,
    required this.target,
    required this.appVersion,
    required this.createdAt,
    this.limits = const BackupLimits(),
    this.quietPeriod = const Duration(seconds: 2),
    this.attempts = 6,
  });

  /// The notes folder.
  final String root;

  /// An existing folder for temporary files.
  final String workFolder;

  /// Where the ZIP is written, which shouldn't be its final place.
  final String target;
  final String appVersion;
  final DateTime createdAt;
  final BackupLimits limits;

  /// A note is only copied once it hasn't been written to for this long,
  /// as its files are written one by one.
  final Duration quietPeriod;

  /// How often to try to copy a note which keeps changing.
  final int attempts;
}

class CreateBackupResult {
  const new({
    required this.noteCount,
    required this.failedNotes,
    required this.fingerprint,
  });

  final int noteCount;

  /// Notes (and folders) which couldn't be read.
  final List<String> failedNotes;
  final String fingerprint;

  bool get isComplete => failedNotes.isEmpty;
}

/// Writes a backup of all notes and verifies it by reading it back.
///
/// If this throws, the target must be discarded.
Future<CreateBackupResult> createBackup(
  CreateBackupRequest request,
  BackupProgressCallback onProgress,
) => _BackupWriter(request, onProgress).write();

/// Called after a file of a note was copied, so tests can change it.
@visibleForTesting
void Function(String name)? debugAfterCopy;

/// Called with the path of a new backup before it's read back, so tests can
/// damage it.
@visibleForTesting
void Function(String path)? debugBeforeVerify;

class _StagedFile {
  const new({
    required this.stat,
    required this.path,
    required this.crc,
    required this.size,
    required this.isDeflated,
  });

  final NoteFileStat stat;
  final String path;
  final int crc;
  final int size;
  final bool isDeflated;
}

/// The file changed or couldn't be read.
class const _SourceException(final Object cause) implements Exception;

class _BackupWriter {
  new(this.request, this.onProgress);

  final CreateBackupRequest request;
  final BackupProgressCallback onProgress;

  late final OutputFileStream output;
  final encoder = ZipEncoder();
  final written = <String, ({int crc, int size})>{};
  final captured = <NoteFileStat>[];
  final failed = <String>[];
  var noteCount = 0;
  var totalBytes = 0;

  Future<CreateBackupResult> write() async {
    if (!Directory(request.root).existsSync()) {
      throw BackupException(.folderUnavailable, request.root);
    }

    output = OutputFileStream(request.target);
    try {
      encoder.startEncode(output);
      await _writeNotes();
      _writeManifest();
      encoder.endEncode();
    } finally {
      output.closeSync();
    }
    _flushToDisk(request.target);
    debugBeforeVerify?.call(request.target);
    _verify();

    return CreateBackupResult(
      noteCount: noteCount,
      failedNotes: failed,
      fingerprint: _fingerprint(captured),
    );
  }

  Future<void> _writeNotes() async {
    final handled = <String>{};
    // Scan again afterwards for notes which were moved or created meanwhile
    for (var pass = 0; pass < 5; pass++) {
      final scan = scanNotes(request.root);
      if (scan.unreadableFolders.contains('')) {
        throw BackupException(.folderUnavailable, request.root);
      }
      for (final folder in scan.unreadableFolders) {
        if (handled.add('$folder/')) failed.add('$folder/');
      }
      for (final deck in scan.decks) {
        if (handled.add(deck)) await _writeNote(deck, const []);
      }
      final notes = scan.notes.entries
          .where((note) => !handled.contains(note.key))
          .toList();
      if (notes.isEmpty) break;
      for (final (index, note) in notes.indexed) {
        handled.add(note.key);
        await _writeNote(note.key, note.value);
        if (pass == 0) onProgress(0.7 * (index + 1) / notes.length);
      }
    }
  }

  /// Also used for flashcards, which are a single file without assets.
  Future<void> _writeNote(String main, List<int> assets) async {
    // It couldn't be restored, so don't pretend that it's safe
    if (unsafeEntryReason(main) != null) {
      failed.add(main);
      return;
    }

    for (var attempt = 0; attempt < request.attempts; attempt++) {
      var before = statNote(request.root, main, assets);
      // Deleted or moved since the scan. If moved, the next scan finds it.
      if (before == null) return;

      if (_wasJustWritten(before)) {
        await Future<void>.delayed(request.quietPeriod);
        final settled = statNote(request.root, main, assets);
        if (settled == null) return;
        if (!_equal(before, settled)) continue;
        before = settled;
      }

      final size = before.fold(0, (sum, file) => sum + file.size);
      if (before.any((file) => file.size > request.limits.maxEntryBytes) ||
          totalBytes + size > request.limits.maxTotalBytes) {
        break;
      }

      final staged = <_StagedFile>[];
      try {
        for (final file in before) {
          staged.add(_stage(file, staged.length));
          debugAfterCopy?.call(file.name);
        }
        final after = statNote(request.root, main, assets);
        if (after == null || !_equal(before, after)) continue;

        staged.forEach(_addToZip);
        totalBytes += size;
        if (deckIdOf(main) == null) noteCount++;
        captured.addAll(before);
        return;
      } on _SourceException {
        await Future<void>.delayed(request.quietPeriod);
      } finally {
        for (final file in staged) {
          File(file.path).deleteSync();
        }
      }
    }
    // Deleted during the last attempt
    if (!File('${request.root}/$main').existsSync()) return;
    failed.add(main);
  }

  bool _wasJustWritten(List<NoteFileStat> files) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return files.any(
      (file) =>
          (now - file.modifiedMillis).abs() <
          request.quietPeriod.inMilliseconds,
    );
  }

  static bool _equal(List<NoteFileStat> a, List<NoteFileStat> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Copies [file] to the work folder. Main files are compressed on the way;
  /// assets are mostly images and PDFs, which already are.
  _StagedFile _stage(NoteFileStat file, int index) {
    final path = '${request.workFolder}/$index.staged';
    final deflate = file.size > 0 && parseNoteFile(file.name)?.asset == null;
    final filter = deflate ? RawZLibFilter.deflateFilter(raw: true) : null;

    final RandomAccessFile source;
    try {
      source = File('${request.root}/${file.name}').openSync();
    } on FileSystemException catch (e) {
      throw _SourceException(e);
    }
    var crc = 0;
    var size = 0;
    final target = File(path).openSync(mode: FileMode.write);
    var finished = false;
    try {
      while (true) {
        final Uint8List chunk;
        try {
          chunk = source.readSync(_chunkSize);
        } on FileSystemException catch (e) {
          throw _SourceException(e);
        }
        if (chunk.isEmpty) break;
        size += chunk.length;
        if (size > file.size) throw const _SourceException('File has grown');
        crc = getCrc32(chunk, crc);
        if (filter == null) {
          target.writeFromSync(chunk);
        } else {
          filter.process(chunk, 0, chunk.length);
          _drain(filter).forEach(target.writeFromSync);
        }
      }
      if (size != file.size) throw const _SourceException('File has shrunk');
      if (filter != null) {
        _drain(filter, end: true).forEach(target.writeFromSync);
      }
      finished = true;
    } finally {
      source.closeSync();
      target.closeSync();
      if (!finished) File(path).deleteSync();
    }
    return _StagedFile(
      stat: file,
      path: path,
      crc: crc,
      size: size,
      isDeflated: deflate,
    );
  }

  void _addToZip(_StagedFile file) {
    final entry = file.size == 0
        ? ArchiveFile.bytes(file.stat.name, Uint8List(0))
        : ArchiveFile.file(
            file.stat.name,
            file.size,
            _StagedContent(InputFileStream(file.path)),
          );
    entry
      ..crc32 = file.crc
      ..compression = file.isDeflated ? .deflate : .none
      ..lastModTime = file.stat.modifiedMillis ~/ 1000;
    encoder.add(entry);
    written[file.stat.name] = (crc: file.crc, size: file.size);
  }

  void _writeManifest() {
    final manifest = BackupManifest(
      appVersion: request.appVersion,
      createdAt: request.createdAt,
      noteCount: noteCount,
      failedNotes: failed,
    );
    encoder.add(
      ArchiveFile.string(
        BackupManifest.entryName,
        jsonEncode(manifest.toJson()),
      )..compression = .none,
    );
  }

  void _verify() {
    try {
      final contents = readBackup(request.target);
      final entries = [
        for (final note in contents.notes) ...note.entries,
        ...contents.decks,
      ];
      if (contents.manifest.noteCount != noteCount ||
          contents.notes.length != noteCount ||
          entries.length != written.length) {
        throw const BackupException(.damaged, 'Wrong number of entries');
      }
      final file = File(request.target).openSync();
      try {
        var verified = 0;
        for (final (index, entry) in entries.indexed) {
          final expected = written[entry.name];
          if (expected == null ||
              expected.crc != entry.crc ||
              expected.size != entry.size) {
            throw BackupException(.damaged, 'Wrong entry ${entry.name}');
          }
          verified += _unpack(
            file,
            entry,
            limits: request.limits,
            remainingBytes: request.limits.maxTotalBytes - verified,
          );
          onProgress(0.7 + 0.3 * (index + 1) / entries.length);
        }
      } finally {
        file.closeSync();
      }
    } on BackupException catch (e) {
      throw BackupException(.verificationFailed, '$e');
    }
  }
}

/// Content which has already been compressed, if it needs to be.
class _StagedContent extends FileContentStream {
  new(super.stream);

  @override
  bool get isCompressed => true;
}

Iterable<List<int>> _drain(RawZLibFilter filter, {bool end = false}) sync* {
  while (true) {
    final data = filter.processed(flush: end, end: end);
    if (data == null) return;
    yield data;
  }
}

void _flushToDisk(String path) {
  final file = File(path).openSync(mode: FileMode.append);
  try {
    file.flushSync();
  } finally {
    file.closeSync();
  }
}

/// A file inside a backup.
class BackupEntry {
  const new({
    required this.name,
    required this.crc,
    required this.size,
    required this.compressedSize,
    required this.isDeflated,
    required this.headerOffset,
  });

  final String name;
  final int crc;

  /// The size according to the ZIP, which isn't to be trusted.
  final int size;
  final int compressedSize;
  final bool isDeflated;
  final int headerOffset;
}

/// A note inside a backup.
class BackupNote {
  const new({required this.main, required this.entries});

  /// The path with its extension but without a leading slash,
  /// e.g. `folder/note.sbn2`.
  final String main;

  /// The main file, followed by the assets in ascending order.
  final List<BackupEntry> entries;

  /// The path without its extension.
  String get path => main.substring(0, main.lastIndexOf('.'));
  String get extension => main.substring(main.lastIndexOf('.'));
}

class BackupContents {
  const new({
    required this.manifest,
    required this.notes,
    this.decks = const [],
    required this.fileSize,
  });

  final BackupManifest manifest;
  final List<BackupNote> notes;

  /// The files with flashcards.
  final List<BackupEntry> decks;
  final int fileSize;
}

/// Lists what's in the backup at [path], without unpacking the notes.
///
/// Throws a [BackupException] if it isn't an intact backup.
BackupContents readBackup(
  String path, [
  BackupLimits limits = const BackupLimits(),
]) {
  final directory = ZipDirectory();
  final input = InputFileStream(path);
  try {
    directory.read(input);
  } on FileSystemException {
    rethrow;
  } catch (e) {
    throw BackupException(.damaged, 'Unreadable ZIP: $e');
  } finally {
    input.closeSync();
  }
  if (directory.filePosition < 0) {
    throw const BackupException(.notABackup, 'Not a ZIP, or cut off');
  }
  if (directory.fileHeaders.length != directory.totalCentralDirectoryEntries) {
    throw const BackupException(.damaged, 'Incomplete list of entries');
  }
  if (directory.fileHeaders.length > limits.maxEntries) {
    throw const BackupException(.tooLarge, 'Too many entries');
  }

  BackupEntry? manifestEntry;
  final names = <String>{};
  final mains = <String, BackupEntry>{};
  final decks = <BackupEntry>[];
  final assets = <String, Map<int, BackupEntry>>{};
  for (final header in directory.fileHeaders) {
    var name = header.filename;
    final isFolder = name.endsWith('/');
    if (isFolder) name = name.substring(0, name.length - 1);
    if (unsafeEntryReason(name) case final reason?) {
      throw BackupException(.unsafe, '$reason: $name');
    }
    if (isFolder) continue;

    final note = parseNoteFile(name);
    final isDeck = deckIdOf(name) != null;
    if (note == null && !isDeck && name != BackupManifest.entryName) continue;
    if (!names.add(name)) {
      throw BackupException(.damaged, 'Duplicate entry: $name');
    }
    final isEncrypted = header.generalPurposeBitFlag & 1 != 0;
    if (isEncrypted ||
        (header.compressionMethod != ZipFile.zipCompressionStore &&
            header.compressionMethod != ZipFile.zipCompressionDeflate)) {
      throw BackupException(.damaged, 'Unsupported entry: $name');
    }
    final entry = BackupEntry(
      name: name,
      crc: header.crc32,
      size: header.uncompressedSize,
      compressedSize: header.compressedSize,
      isDeflated: header.compressionMethod == ZipFile.zipCompressionDeflate,
      headerOffset: header.localHeaderOffset,
    );
    if (isDeck) {
      decks.add(entry);
    } else if (note == null) {
      manifestEntry = entry;
    } else if (note.asset case final asset?) {
      (assets[note.main] ??= {})[asset] = entry;
    } else {
      mains[note.main] = entry;
    }
  }

  if (manifestEntry == null) {
    throw const BackupException(.notABackup, 'No manifest');
  }
  return BackupContents(
    manifest: _readManifest(path, manifestEntry),
    notes: [
      for (final main in mains.keys.toList()..sort())
        BackupNote(
          main: main,
          entries: [
            mains[main]!,
            for (final asset
                in (assets[main] ?? const {}).keys.toList()..sort())
              assets[main]![asset]!,
          ],
        ),
    ],
    decks: decks,
    fileSize: File(path).lengthSync(),
  );
}

/// Reads the manifests of the backups at [paths], leaving out damaged ones.
Map<String, BackupManifest> readManifests(List<String> paths) {
  final manifests = <String, BackupManifest>{};
  for (final path in paths) {
    try {
      manifests[path] = readBackup(path).manifest;
    } on BackupException {
      // Neither listed nor deleted
    } on FileSystemException {
      // Same
    }
  }
  return manifests;
}

BackupManifest _readManifest(String path, BackupEntry entry) {
  final bytes = BytesBuilder(copy: false);
  final file = File(path).openSync();
  try {
    const maxBytes = 64 * 1024 * 1024;
    _unpack(
      file,
      entry,
      limits: const BackupLimits(maxEntryBytes: maxBytes),
      remainingBytes: maxBytes,
      onChunk: bytes.add,
    );
  } finally {
    file.closeSync();
  }
  try {
    return .fromJson(jsonDecode(utf8.decode(bytes.takeBytes())));
  } on NewerBackupException {
    throw const BackupException(.newerVersion);
  } on FormatException catch (e) {
    throw BackupException(.notABackup, '$e');
  }
}

/// Unpacks [entry] of [zip] and checks it. Returns its size.
///
/// The size is counted while unpacking; the headers can say anything.
int _unpack(
  RandomAccessFile zip,
  BackupEntry entry, {
  required BackupLimits limits,
  required int remainingBytes,
  void Function(Uint8List chunk)? onChunk,
}) {
  final maxBytes = entry.size;
  if (maxBytes > limits.maxEntryBytes || maxBytes > remainingBytes) {
    throw BackupException(.tooLarge, entry.name);
  }

  zip.setPositionSync(entry.headerOffset);
  final header = zip.readSync(30);
  if (header.length < 30) throw BackupException(.damaged, entry.name);
  final headerData = ByteData.sublistView(header);
  if (headerData.getUint32(0, Endian.little) != ZipFile.zipSignature) {
    throw BackupException(.damaged, entry.name);
  }
  zip.setPositionSync(
    entry.headerOffset +
        30 +
        headerData.getUint16(26, Endian.little) +
        headerData.getUint16(28, Endian.little),
  );

  var crc = 0;
  var size = 0;
  void add(List<int> data) {
    final chunk = data is Uint8List ? data : Uint8List.fromList(data);
    size += chunk.length;
    if (size > maxBytes) {
      throw BackupException(.tooLarge, '${entry.name} is larger than it says');
    }
    crc = getCrc32(chunk, crc);
    onChunk?.call(chunk);
  }

  final filter = entry.isDeflated
      ? RawZLibFilter.inflateFilter(raw: true)
      : null;
  try {
    var remaining = entry.compressedSize;
    while (remaining > 0) {
      final chunk = zip.readSync(
        remaining < _chunkSize ? remaining : _chunkSize,
      );
      if (chunk.isEmpty) throw BackupException(.damaged, entry.name);
      remaining -= chunk.length;
      if (filter == null) {
        add(chunk);
      } else {
        filter.process(chunk, 0, chunk.length);
        _drain(filter).forEach(add);
      }
    }
    if (filter != null) _drain(filter, end: true).forEach(add);
  } on FormatException catch (e) {
    throw BackupException(.damaged, '${entry.name}: $e');
  }
  if (size != entry.size || crc != entry.crc) {
    throw BackupException(.damaged, '${entry.name} has a wrong checksum');
  }
  return size;
}

class UnpackNoteRequest {
  const new({
    required this.zip,
    required this.note,
    required this.targetFolder,
    required this.existing,
    required this.remainingBytes,
    this.limits = const BackupLimits(),
  });

  final String zip;
  final BackupNote note;

  /// An existing, empty folder.
  final String targetFolder;

  /// Absolute paths of the main files of notes to compare with.
  final List<String> existing;
  final int remainingBytes;
  final BackupLimits limits;
}

class UnpackedNote {
  const new({
    required this.files,
    required this.size,
    required this.identicalTo,
  });

  /// The paths of the unpacked files, in the order of [BackupNote.entries].
  final List<String> files;
  final int size;

  /// The existing note with the same contents, if there is one.
  final String? identicalTo;
}

/// Unpacks and checks a whole note, and compares it with existing ones.
UnpackedNote unpackNote(UnpackNoteRequest request) {
  final files = <String>[];
  var size = 0;
  final zip = File(request.zip).openSync();
  try {
    for (final entry in request.note.entries) {
      final path = '${request.targetFolder}/${files.length}.unpacked';
      final target = File(path).openSync(mode: FileMode.write);
      try {
        size += _unpack(
          zip,
          entry,
          limits: request.limits,
          remainingBytes: request.remainingBytes - size,
          onChunk: target.writeFromSync,
        );
      } finally {
        target.closeSync();
      }
      files.add(path);
    }
  } finally {
    zip.closeSync();
  }

  String? identicalTo;
  for (final main in request.existing) {
    if (_isSameNote(request.note, files, main)) {
      identicalTo = main;
      break;
    }
  }
  return UnpackedNote(files: files, size: size, identicalTo: identicalTo);
}

bool _isSameNote(BackupNote note, List<String> files, String existingMain) {
  final separator = existingMain.replaceAll('\\', '/').lastIndexOf('/');
  final folder = existingMain.substring(0, separator);
  final name = existingMain.substring(separator + 1);
  final suffixes = [
    for (final entry in note.entries) entry.name.substring(note.main.length),
  ];
  final existing = statNote(folder, name, [
    for (final suffix in suffixes.skip(1)) int.parse(suffix.substring(1)),
  ]);
  if (existing == null || existing.length != files.length) return false;
  for (final (index, file) in existing.indexed) {
    if (file.name != '$name${suffixes[index]}') return false;
    final path = '$folder/${file.name}';
    if (_haveSameContents(path, files[index])) continue;
    // Either of them can be compressed
    if (index > 0 || !_haveSamePlainContents(path, files[index])) return false;
  }
  return true;
}

bool _haveSamePlainContents(String pathA, String pathB) {
  final sizeA = File(pathA).lengthSync(), sizeB = File(pathB).lengthSync();
  final plainSizeA = NoteCompression.plainSizeSync(pathA, sizeA);
  final plainSizeB = NoteCompression.plainSizeSync(pathB, sizeB);
  if (plainSizeA != plainSizeB) return false;
  // Both are plain, which was already compared
  if (plainSizeA == sizeA && plainSizeB == sizeB) return false;
  try {
    final a = NoteCompression.decode(File(pathA).readAsBytesSync());
    final b = NoteCompression.decode(File(pathB).readAsBytesSync());
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  } on FormatException {
    return false;
  }
}

bool _haveSameContents(String pathA, String pathB) {
  final a = File(pathA).openSync();
  try {
    final b = File(pathB).openSync();
    try {
      if (a.lengthSync() != b.lengthSync()) return false;
      while (true) {
        final chunkA = a.readSync(_chunkSize);
        final chunkB = b.readSync(_chunkSize);
        if (chunkA.length != chunkB.length) return false;
        if (chunkA.isEmpty) return true;
        for (var i = 0; i < chunkA.length; i++) {
          if (chunkA[i] != chunkB[i]) return false;
        }
      }
    } finally {
      b.closeSync();
    }
  } finally {
    a.closeSync();
  }
}
