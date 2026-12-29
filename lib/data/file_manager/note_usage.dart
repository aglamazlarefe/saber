import 'package:saber/data/prefs.dart';
import 'package:saber/pages/editor/editor.dart';

/// When each note was last opened, to find the ones to compress.
///
/// Only notes opened in the last [idleDays] are stored, so this stays small.
/// A missing note counts from the first day that this was recorded.
abstract final class NoteUsage {
  static const idleDays = 30;

  /// Days since the epoch in the local calendar.
  static int dayOf(DateTime date) => DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(1970)).inDays;

  static Future<void> _waitUntilRead() => Future.wait([
    if (!stows.noteOpenedDays.loaded) stows.noteOpenedDays.waitUntilRead(),
    if (!stows.noteUsageSince.loaded) stows.noteUsageSince.waitUntilRead(),
  ]);

  /// Starts counting if this is the first day. Returns that day.
  static Future<int> start({DateTime? now}) async {
    await _waitUntilRead();
    final today = dayOf(now ?? DateTime.now());
    final since = stows.noteUsageSince.value;
    // A day in the future comes from a clock that was wrong
    if (since == 0 || since > today) stows.noteUsageSince.value = today;
    return stows.noteUsageSince.value;
  }

  /// Call this when the note at [notePath] (without extension) was opened.
  /// It's only written once a day for each note.
  static Future<void> markOpened(String notePath, {DateTime? now}) async {
    await _waitUntilRead();
    final today = dayOf(now ?? DateTime.now());
    final days = stows.noteOpenedDays.value;
    if (days[notePath] == today) return;
    stows.noteOpenedDays.value = {
      for (final MapEntry(key: path, value: day) in days.entries)
        if (today - day < idleDays) path: day > today ? today : day,
      notePath: today,
    };
  }

  static String? _noteOf(String filePath) => filePath.endsWith(Editor.extension)
      ? filePath
            .substring(0, filePath.length - Editor.extension.length)
            .replaceAll('\\', '/')
      : null;

  static Future<void> onFileRenamed(String fromPath, String toPath) async {
    final from = _noteOf(fromPath), to = _noteOf(toPath);
    if (from == null || to == null || from == to) return;
    await _waitUntilRead();
    final days = stows.noteOpenedDays.value;
    if (!days.containsKey(from) && !days.containsKey(to)) return;
    stows.noteOpenedDays.value = {
      for (final MapEntry(key: path, value: day) in days.entries)
        if (path != from && path != to) path: day,
      to: ?days[from],
    };
  }

  /// Also for notes moved to the trash: restoring them sets their modified
  /// time, which counts like opening them.
  static Future<void> onFileRemoved(String filePath) async {
    final note = _noteOf(filePath);
    if (note == null) return;
    await _waitUntilRead();
    final days = stows.noteOpenedDays.value;
    if (!days.containsKey(note)) return;
    stows.noteOpenedDays.value = {...days}..remove(note);
  }
}
