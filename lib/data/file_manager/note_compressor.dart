import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/file_manager/note_usage.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/pages/editor/editor.dart';

/// Compresses notes that weren't opened for a month.
///
/// The file keeps its name and modified time, so nothing else notices.
/// It's only replaced by a copy that was read back from disk and unpacked to
/// exactly the same bytes; in any doubt, it's left alone.
class NoteCompressor {
  new({this.delay = const Duration(minutes: 2), this._now = DateTime.now});

  static final log = Logger('NoteCompressor');

  static final instance = NoteCompressor();

  /// The rest is done on the following days.
  static const maxNotesPerRun = 200;

  /// In the trash folder, which is on the same file system but hidden from
  /// listings and sync. There's only one, so a leftover is replaced.
  static const tempName = 'compressing.tmp';

  /// How long the app must have been left alone before a run.
  final Duration delay;
  final DateTime Function() _now;

  AppLifecycleListener? _lifecycleListener;
  Timer? _timer;
  var _openEditors = 0;
  var _inBackground = false;
  var _running = false;
  var _stopped = false;

  /// Call this once the app is running.
  Future<void> start() async {
    if (_lifecycleListener != null) return;
    _lifecycleListener = AppLifecycleListener(
      onHide: () {
        _inBackground = true;
        stop();
      },
      onShow: () {
        _inBackground = false;
        _schedule();
      },
    );
    await NoteUsage.start(now: _now());
    await Future.wait([
      stows.compressOldNotes.waitUntilRead(),
      stows.lastNoteCompression.waitUntilRead(),
    ]);
    stows.compressOldNotes.addListener(_onSettingChanged);
    _schedule();
  }

  @visibleForTesting
  void dispose() {
    stop();
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    stows.compressOldNotes.removeListener(_onSettingChanged);
  }

  void _onSettingChanged() =>
      stows.compressOldNotes.value ? _schedule() : stop();

  void editorOpened() {
    _openEditors++;
    stop();
  }

  void editorClosed() {
    _openEditors--;
    _schedule();
  }

  /// Stops before the next note is replaced.
  void stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
  }

  bool get _isAllowed =>
      stows.compressOldNotes.value && _openEditors == 0 && !_inBackground;

  @visibleForTesting
  bool get isScheduled => _timer != null;

  void _schedule() {
    if (_lifecycleListener == null || !_isAllowed) return;
    if (stows.lastNoteCompression.value == NoteUsage.dayOf(_now())) return;
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(
        run().catchError((Object e, StackTrace st) {
          log.severe('Failed to compress old notes: $e', e, st);
          return 0;
        }),
      );
    });
  }

  /// Compresses the notes that are due, unless this was already done today.
  /// Returns how many were compressed.
  Future<int> run() async {
    if (_running || !_isAllowed) return 0;
    final today = NoteUsage.dayOf(_now());
    if (stows.lastNoteCompression.value == today) return 0;
    if (BackupManager.instance.progress.value != null) {
      _schedule();
      return 0;
    }

    _running = true;
    _stopped = false;
    var compressed = 0;
    try {
      final root = FileManager.documentsDirectory;
      final since = await NoteUsage.start(now: _now());
      stows.lastNoteCompression.value = today;
      _deleteTemp(root);

      final notes = await _findInIsolate(
        root,
        Map.of(stows.noteOpenedDays.value),
        since,
        today,
      );
      for (final notePath in notes.take(maxNotesPerRun)) {
        if (Editor.isReservedPath(notePath)) continue;
        if (!_mayReplace(root, notePath)) {
          if (_stopped || !_isAllowed) break;
          continue;
        }
        switch (await _compress(root, notePath)) {
          case .done:
            compressed++;
          case .changed:
            break;
          case .unsuitable:
            // Don't try the same note every day
            await NoteUsage.markOpened(notePath, now: _now());
          case .failed:
            await NoteUsage.markOpened(notePath, now: _now());
            // Something is wrong, e.g. the disk is full
            return compressed;
        }
        // Leaves time for whatever the user is doing
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return compressed;
    } finally {
      _running = false;
      if (compressed > 0) log.info('Compressed $compressed notes');
    }
  }

  bool _mayReplace(String root, String notePath) =>
      !_stopped &&
      _isAllowed &&
      root == FileManager.documentsDirectory &&
      FileManager.changesInProgress == 0 &&
      !OpenNotes.instance.contains(notePath);

  static String _tempPath(String root) =>
      '$root${TrashManager.rootPath}/$tempName';

  /// Left behind if the app was killed.
  static void _deleteTemp(String root) {
    try {
      final temp = File(_tempPath(root));
      if (temp.existsSync()) temp.deleteSync();
    } on FileSystemException catch (e, st) {
      log.warning('Failed to delete a temporary file', e, st);
    }
  }

  /// Called before a note is replaced, so tests can change it meanwhile.
  @visibleForTesting
  static void Function(String notePath)? debugBeforeReplace;

  Future<_Outcome> _compress(String root, String notePath) async {
    final file = File('$root$notePath${Editor.extension}');
    final temp = File(_tempPath(root));
    try {
      final copy = await _prepareInIsolate(file.path, temp.path);
      if (copy.outcome != .done) return copy.outcome;
      debugBeforeReplace?.call(notePath);

      // No await from here on, so that nothing in the app can start to write,
      // move or delete the note. What was started before is in progress.
      if (!_mayReplace(root, notePath)) return .changed;
      final stat = file.statSync();
      if (stat.type != .file ||
          stat.size != copy.size ||
          stat.modified != copy.modified) {
        return .changed;
      }
      final tempStat = temp.statSync();
      _replaced[file.path.replaceAll('\\', '/')] = (
        size: tempStat.size,
        modified: tempStat.modified,
      );
      temp.renameSync(file.path);
      return .done;
    } on FileSystemException catch (e, st) {
      log.warning('Failed to compress a note', e, st);
      return .failed;
    } finally {
      _deleteTemp(root);
    }
  }

  /// The files that were replaced, and what they looked like afterwards.
  static final _replaced = <String, ({int size, DateTime modified})>{};

  /// Whether a change of [path] reported by the file system is only that it
  /// was compressed. Its contents are the same, so nothing has to be updated.
  static bool isOwnChange(String path) {
    path = path.replaceAll('\\', '/');
    final replaced = _replaced[path];
    if (replaced == null) return false;
    final stat = FileStat.statSync(path);
    if (stat.size == replaced.size && stat.modified == replaced.modified) {
      return true;
    }
    _replaced.remove(path);
    return false;
  }
}

enum _Outcome {
  done,

  /// Changed or in use, so it isn't touched now.
  changed,

  /// Already compressed, not a normal note, or it would hardly get smaller.
  unsuitable,
  failed,
}

typedef _Copy = ({_Outcome outcome, int size, DateTime? modified});

// The closures given to an isolate are made by these functions, because
// otherwise they would also hold on to variables that can't be sent.

Future<List<String>> _findInIsolate(
  String root,
  Map<String, int> openedDays,
  int since,
  int today,
) => Isolate.run(() => findNotesToCompress(root, openedDays, since, today));

Future<_Copy> _prepareInIsolate(String path, String tempPath) =>
    Isolate.run(() => _prepareCopy(path, tempPath));

/// Files up to one block of the disk don't get any smaller.
const _minSize = 4096;

/// The paths (without extension) of the plain notes in [root] which weren't
/// opened or changed for [NoteUsage.idleDays]. The largest are first.
///
/// The modified time can only postpone this, e.g. for a new or restored note
/// that was never opened. An old one doesn't make a note due before the rest.
@visibleForTesting
List<String> findNotesToCompress(
  String root,
  Map<String, int> openedDays,
  int since,
  int today,
) {
  final latest = today - NoteUsage.idleDays;
  if (since > latest) return const [];

  final found = <({String path, int size})>[];
  final folders = [''];
  while (folders.isNotEmpty) {
    final folder = folders.removeLast();
    final List<FileSystemEntity> children;
    try {
      children = Directory('$root$folder').listSync(followLinks: false);
    } on FileSystemException {
      continue;
    }
    for (final child in children) {
      final path =
          '$folder/${child.path.replaceAll('\\', '/').split('/').last}';
      if (child is Directory) {
        if (!TrashManager.isTrashPath(path)) folders.add(path);
        continue;
      }
      if (child is! File || !path.endsWith(Editor.extension)) continue;
      final notePath = path.substring(0, path.length - Editor.extension.length);
      if ((openedDays[notePath] ?? 0) > latest) continue;
      final stat = child.statSync();
      if (stat.type != .file || stat.size <= _minSize) continue;
      if (NoteUsage.dayOf(stat.modified) > latest) continue;
      if (_isCompressed(child)) continue;
      found.add((path: notePath, size: stat.size));
    }
  }
  found.sort((a, b) => b.size.compareTo(a.size));
  return [for (final note in found) note.path];
}

bool _isCompressed(File file) {
  try {
    final opened = file.openSync();
    try {
      return NoteCompression.isCompressed(opened.readSync(8));
    } finally {
      opened.closeSync();
    }
  } on FileSystemException {
    // Left alone
    return true;
  }
}

/// Writes a compressed copy of the note at [path] to [tempPath], and checks
/// it by reading it back.
_Copy _prepareCopy(String path, String tempPath) {
  _Copy result(_Outcome outcome) => (outcome: outcome, size: 0, modified: null);

  final file = File(path);
  final before = file.statSync();
  if (before.type != .file) return result(.changed);
  final plain = file.readAsBytesSync();
  if (plain.length != before.size) return result(.changed);
  if (NoteCompression.isCompressed(plain) ||
      !NoteCompression.isPlainNote(plain)) {
    return result(.unsuitable);
  }
  final compressed = NoteCompression.encode(plain);
  if (compressed.length > plain.length * 0.9) return result(.unsuitable);

  final temp = File(tempPath);
  temp.parent.createSync(recursive: true);
  temp.writeAsBytesSync(compressed);
  temp.setLastModifiedSync(before.modified);
  final opened = temp.openSync(mode: FileMode.append);
  try {
    opened.flushSync();
  } finally {
    opened.closeSync();
  }

  final Uint8List restored;
  try {
    final written = temp.readAsBytesSync();
    if (!NoteCompression.isCompressed(written)) return result(.failed);
    restored = NoteCompression.decode(written);
  } on FormatException {
    return result(.failed);
  }
  if (!_equal(plain, restored)) return result(.failed);
  // Some file systems only store it roughly, which would look like a change
  if (temp.statSync().modified != before.modified) return result(.failed);

  final after = file.statSync();
  if (after.type != .file ||
      after.size != before.size ||
      after.modified != before.modified) {
    return result(.changed);
  }
  return (outcome: .done, size: before.size, modified: before.modified);
}

bool _equal(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
