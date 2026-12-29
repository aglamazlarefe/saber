import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/search/note_text.dart';
import 'package:saber/pages/editor/editor.dart';

/// The first match on a page. The match is at [start] to [end] in [snippet].
class NoteTextMatch {
  const new({
    required this.pageIndex,
    required this.snippet,
    required this.start,
    required this.end,
  });

  final int pageIndex;
  final String snippet;
  final int start;
  final int end;
}

class NoteTextResult {
  const new(this.notePath, this.matches);

  final String notePath;

  /// One for each page with a match, in page order.
  final List<NoteTextMatch> matches;
}

class NoteSearchProgress {
  const new({
    required this.results,
    required this.checked,
    required this.total,
    this.isReading = false,
    this.isLimited = false,
    this.isDone = false,
  });

  /// The results so far. Results are only ever added at the end.
  final List<NoteTextResult> results;
  final int checked;
  final int total;

  /// Whether new and changed notes are being read, which can take a while.
  final bool isReading;

  /// Whether the search stopped at [NoteTextSearch.maxNotes].
  final bool isLimited;
  final bool isDone;
}

/// Searches the text inside notes: typed text, text boxes and imported PDFs.
///
/// The text of each note is kept in an index file in [directory]. The index is
/// only updated while searching, for notes whose size or modified time changed.
/// Notes themselves are never written.
class NoteTextSearch {
  new({
    required this.directory,
    this.pdfTexts = const PdfrxTextSource(),
    this.batchSize = 32,
  });

  static final log = Logger('NoteTextSearch');

  /// Replaced in tests.
  static var instance = NoteTextSearch(directory: _defaultDirectory);

  static const minQueryLength = 2;

  /// How many notes with matches are listed.
  static const maxNotes = 50;

  static bool isSearchable(String query) =>
      noteTextNeedle(query).length >= minQueryLength;

  /// Not in the support directory, so that the system can delete the index if
  /// storage is low, and doesn't include it in device backups.
  static Future<String> _defaultDirectory() async =>
      p.join((await getApplicationCacheDirectory()).path, 'note_search');

  final Future<String> Function() directory;
  final PdfTextSource pdfTexts;

  /// How many notes are looked up in the index between progress reports.
  final int batchSize;

  /// Searches run one after another, as they write the same index.
  Future<void> _queue = Future.value();

  /// The PDF pages read before the last search was cancelled, so that typing
  /// another letter doesn't start a long PDF from the beginning.
  ({String notePath, _Stamp stamp, Map<(int, int), String> texts})? _unfinished;

  /// Searches [notes] (paths to modified times), the newest first.
  ///
  /// [isCancelled] is checked between batches, notes and PDF pages.
  Future<void> search(
    String query, {
    required Map<String, DateTime> notes,
    required bool Function() isCancelled,
    required void Function(NoteSearchProgress progress) onProgress,
  }) {
    final search = _queue.then((_) async {
      if (isCancelled()) return;
      await _search(noteTextNeedle(query), notes, isCancelled, onProgress);
    });
    _queue = search.catchError((Object _) {});
    return search;
  }

  Future<void> _search(
    String needle,
    Map<String, DateTime> notes,
    bool Function() isCancelled,
    void Function(NoteSearchProgress progress) onProgress,
  ) async {
    if (needle.length < minQueryLength) return;
    final index = await directory();
    final notePaths = notes.keys.toList()
      ..sort((a, b) => notes[b]!.compareTo(notes[a]!));

    final results = <NoteTextResult>[];
    final outdated = <String>[];
    var checked = 0;
    var isLimited = false;

    void add(List<NoteTextResult> found) {
      final room = maxNotes - results.length;
      results.addAll(found.take(room));
      isLimited =
          found.length > room ||
          results.length == maxNotes && checked < notes.length;
    }

    void report({bool isReading = false, bool isDone = false}) {
      if (isCancelled()) return;
      onProgress(
        NoteSearchProgress(
          results: List.of(results),
          checked: checked,
          total: notes.length,
          isReading: isReading,
          isLimited: isLimited,
          isDone: isDone,
        ),
      );
    }

    for (var i = 0; i < notePaths.length && !isLimited; i += batchSize) {
      final batch = notePaths.sublist(i, min(i + batchSize, notePaths.length));
      final found = await _searchIndexInIsolate(
        FileManager.documentsDirectory,
        index,
        batch,
        needle,
      );
      if (isCancelled()) return;
      outdated.addAll(found.outdated);
      checked += batch.length - found.outdated.length;
      add(found.results);
      report();
    }

    if (outdated.isNotEmpty && !isLimited) {
      report(isReading: true);
      for (final notePath in outdated) {
        final found = await _update(index, notePath, needle, isCancelled);
        if (isCancelled()) return;
        checked++;
        add([?found]);
        if (isLimited) break;
        report(isReading: true);
      }
    }

    report(isDone: true);
    await _pruneInIsolate(index, notePaths);
  }

  /// Reads a note into the index, and searches it.
  Future<NoteTextResult?> _update(
    String index,
    String notePath,
    String needle,
    bool Function() isCancelled,
  ) async {
    final note = await _readNoteInIsolate(
      FileManager.documentsDirectory,
      index,
      notePath,
      needle,
    );
    if (note.error != null) {
      log.warning('Skipped a note that could not be read: ${note.error}');
      return null;
    }
    if (note.pages.isEmpty) return note.result;

    final stamp = note.stamp!;
    final unfinished = _unfinished;
    _unfinished = null;
    final texts = unfinished?.notePath == notePath && unfinished?.stamp == stamp
        ? unfinished!.texts
        : <(int, int), String>{};

    final pagesOfAssets = <int, Set<int>>{};
    for (final page in note.pages) {
      for (final (asset, pdfPage) in page.pdfs) {
        (pagesOfAssets[asset] ??= {}).add(pdfPage);
      }
    }
    final missingAssets = <int>[];
    for (final MapEntry(key: asset, value: pdfPages) in pagesOfAssets.entries) {
      final file = FileManager.getFile('$notePath${Editor.extension}.$asset');
      if (!file.existsSync()) {
        missingAssets.add(asset);
        continue;
      }
      pdfPages.removeWhere((pdfPage) => texts.containsKey((asset, pdfPage)));
      if (pdfPages.isEmpty) continue;
      try {
        await for (final (pdfPage, text) in pdfTexts.read(file, pdfPages)) {
          texts[(asset, pdfPage)] = text;
          if (isCancelled()) break;
        }
      } catch (e) {
        log.warning('Skipped a PDF that could not be read: ${e.runtimeType}');
      }
      if (isCancelled()) {
        _unfinished = (notePath: notePath, stamp: stamp, texts: texts);
        return null;
      }
    }

    return _storeInIsolate(index, notePath, needle, stamp, missingAssets, [
      for (final page in note.pages)
        [page.text, for (final pdf in page.pdfs) ?texts[pdf]].join('\n'),
    ]);
  }
}

/// The size and modified time of a note file.
typedef _Stamp = ({int size, int modified});

// The closures given to an isolate are made by these functions, because
// otherwise they would also hold on to variables that can't be sent.

Future<({List<NoteTextResult> results, List<String> outdated})>
_searchIndexInIsolate(
  String root,
  String index,
  List<String> notePaths,
  String needle,
) => Isolate.run(() {
  final results = <NoteTextResult>[];
  final outdated = <String>[];
  for (final notePath in notePaths) {
    final stamp = _stampOf(root, notePath);
    // Old .sbn notes have no text to read
    if (stamp == null) continue;
    final pages = _readEntry(root, index, notePath, stamp);
    if (pages == null) {
      outdated.add(notePath);
    } else if (findInPages(notePath, pages, needle) case final result?) {
      results.add(result);
    }
  }
  return (results: results, outdated: outdated);
});

/// Reads a note. If it has no PDFs, it's also added to the index and searched,
/// and no pages are returned.
Future<
  ({
    _Stamp? stamp,
    List<RawNotePage> pages,
    NoteTextResult? result,
    String? error,
  })
>
_readNoteInIsolate(String root, String index, String notePath, String needle) =>
    Isolate.run(() {
      // Before reading, so that a change made meanwhile is noticed next time
      final stamp = _stampOf(root, notePath);
      if (stamp == null) {
        return (
          stamp: null,
          pages: const <RawNotePage>[],
          result: null,
          error: null,
        );
      }
      final List<RawNotePage> pages;
      try {
        final bytes = File('$root$notePath${Editor.extension}')
            .readAsBytesSync();
        pages = parseNotePages(bytes);
      } catch (e) {
        // Remembered as having no text, unless it may be readable next time
        if (e is! FileSystemException) {
          _writeEntry(index, notePath, stamp, const [], const []);
        }
        return (
          stamp: stamp,
          pages: const <RawNotePage>[],
          result: null,
          error: '${e.runtimeType}',
        );
      }
      if (pages.any((page) => page.pdfs.isNotEmpty)) {
        return (stamp: stamp, pages: pages, result: null, error: null);
      }
      final texts = [
        for (final page in pages) _limit(cleanNoteText(page.text)),
      ];
      _writeEntry(index, notePath, stamp, const [], texts);
      final result = findInPages(notePath, texts, needle);
      return (
        stamp: stamp,
        pages: const <RawNotePage>[],
        result: result,
        error: null,
      );
    });

Future<NoteTextResult?> _storeInIsolate(
  String index,
  String notePath,
  String needle,
  _Stamp stamp,
  List<int> missingAssets,
  List<String> pages,
) => Isolate.run(() {
  final texts = [for (final page in pages) _limit(cleanNoteText(page))];
  _writeEntry(index, notePath, stamp, missingAssets, texts);
  return findInPages(notePath, texts, needle);
});

/// Deletes the text of notes that no longer exist.
Future<void> _pruneInIsolate(String index, List<String> notePaths) =>
    Isolate.run(() {
      final directory = Directory(index);
      if (!directory.existsSync()) return;
      final known = {for (final path in notePaths) p.basename(_entry(path))};
      for (final file in directory.listSync()) {
        if (known.contains(p.basename(file.path))) continue;
        try {
          file.deleteSync();
        } on FileSystemException {
          // It's tried again after the next search
        }
      }
    });

_Stamp? _stampOf(String root, String notePath) {
  final stat = File('$root$notePath${Editor.extension}').statSync();
  if (stat.type == FileSystemEntityType.notFound) return null;
  return (size: stat.size, modified: stat.modified.millisecondsSinceEpoch);
}

/// Bump this if the text of notes is read or cleaned in another way.
const _indexVersion = 1;

String _entry(String notePath) =>
    '${sha256.convert(utf8.encode(notePath))}.json';

/// The text of each page, or null if it has to be read again.
List<String>? _readEntry(
  String root,
  String index,
  String notePath,
  _Stamp stamp,
) {
  final file = File(p.join(index, _entry(notePath)));
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync()) as Map;
    if (json['v'] != _indexVersion || json['m'] != stamp.modified) return null;
    if (json['s'] != stamp.size) {
      // The text is still the same if the note was only compressed
      final path = '$root$notePath${Editor.extension}';
      if (json['s'] != NoteCompression.plainSizeSync(path, stamp.size)) {
        return null;
      }
    }
    // PDFs can arrive after the note, e.g. when syncing
    for (final asset in json['x'] as List) {
      final path = '$root$notePath${Editor.extension}.$asset';
      if (File(path).existsSync()) return null;
    }
    return (json['p'] as List).cast<String>();
  } catch (_) {
    return null;
  }
}

void _writeEntry(
  String index,
  String notePath,
  _Stamp stamp,
  List<int> missingAssets,
  List<String> pages,
) {
  try {
    Directory(index).createSync(recursive: true);
    File(p.join(index, _entry(notePath))).writeAsStringSync(
      jsonEncode({
        'v': _indexVersion,
        's': stamp.size,
        'm': stamp.modified,
        'x': missingAssets,
        'p': pages,
      }),
    );
  } on FileSystemException {
    // The note is read again by the next search
  }
}

const _maxPageLength = 50000;

String _limit(String text) =>
    text.length > _maxPageLength ? text.substring(0, _maxPageLength) : text;

/// How many pages of one note are returned.
const _maxPages = 200;

/// Finds [needle] (see [noteTextNeedle]) in the cleaned text of each page.
@visibleForTesting
NoteTextResult? findInPages(
  String notePath,
  List<String> pages,
  String needle,
) {
  final matches = <NoteTextMatch>[];
  for (var i = 0; i < pages.length && matches.length < _maxPages; i++) {
    final folded = NoteIndex.fold(pages[i]);
    final index = folded.indexOf(needle);
    if (index < 0) continue;
    // Positions are the same unless folding changed the length
    final text = folded.length == pages[i].length ? pages[i] : folded;
    matches.add(_snippet(text, i, index, index + needle.length));
  }
  return matches.isEmpty ? null : NoteTextResult(notePath, matches);
}

/// The match starts early in the snippet, so that it's visible on one line.
NoteTextMatch _snippet(String text, int pageIndex, int start, int end) {
  const before = 24, after = 160;

  var from = max(0, start - before);
  if (from > 0) {
    // Start with a whole word, or at least with a whole character
    final space = text.indexOf(' ', from);
    if (space >= 0 && space < start) {
      from = space + 1;
    } else if (_isLowSurrogate(text, from)) {
      from++;
    }
  }
  var to = min(text.length, end + after);
  if (_isLowSurrogate(text, to)) to--;

  final prefix = from > 0 ? '…' : '';
  final suffix = to < text.length ? '…' : '';
  return NoteTextMatch(
    pageIndex: pageIndex,
    snippet: '$prefix${text.substring(from, to)}$suffix',
    start: start - from + prefix.length,
    end: end - from + prefix.length,
  );
}

bool _isLowSurrogate(String text, int index) =>
    index < text.length && (text.codeUnitAt(index) & 0xFC00) == 0xDC00;
