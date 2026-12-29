import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/flashcards/flashcard.dart';
import 'package:saber/data/flashcards/flashcard_files.dart';
import 'package:saber/data/flashcards/flashcard_scheduler.dart';

/// A file which can't be used. It is left as it is.
typedef DeckProblem = ({String fileName, bool isNewerVersion});

/// What happened to a deck from a backup.
enum DeckRestoreResult {
  added,

  /// There is a different version of the deck, so this one was added as a copy.
  copied,
  identical,
}

/// Thrown when changing a deck that doesn't exist (any more).
class const DeckMissingException() implements Exception;

/// The decks of flashcards, one JSON file each. See [flashcardsFolder].
///
/// They are read once and then kept in memory. All changes run one after
/// another, and each is on disk before it is visible in the app. A file is
/// replaced as a whole, so it can't be cut off if the app is killed.
class FlashcardStore extends ChangeNotifier {
  new _();

  static final log = Logger('FlashcardStore');

  static final instance = FlashcardStore._();

  Map<String, FlashcardDeck>? _decks;
  var _problems = const <DeckProblem>[];

  /// The notes folder that [_decks] were read from.
  String? _loadedFrom;

  /// How often the folder was read.
  @visibleForTesting
  var debugLoads = 0;

  /// Called after a temporary file was written but before it replaces the
  /// deck, so tests can simulate a crash.
  @visibleForTesting
  void Function()? debugBeforeRename;

  Future<void> _queue = Future.value();

  bool get isLoaded => _decks != null;

  /// All decks, sorted by name. Empty until [load] was called.
  List<FlashcardDeck> get decks => (_decks?.values ?? const <FlashcardDeck>[])
      .sortedBy((deck) => NoteIndex.fold(deck.name));

  /// Files which look like decks but can't be read.
  List<DeckProblem> get problems => _problems;

  FlashcardDeck? find(String id) => _decks?[id];

  FlashcardDeck? findByName(String name) {
    final folded = NoteIndex.fold(name.trim());
    return _decks?.values.firstWhereOrNull(
      (deck) => NoteIndex.fold(deck.name) == folded,
    );
  }

  ({int day, int count})? _dueCache;

  /// The number of cards to study today, or null until [load] was called.
  /// Counted again only if a card or the day has changed.
  int? dueCount(DateTime now) {
    final decks = _decks;
    if (decks == null) return null;
    final day = studyDayOf(now);
    if (_dueCache case final cache? when cache.day == day) return cache.count;
    final count = decks.values.map((deck) => countDue(deck, now).total).sum;
    _dueCache = (day: day, count: count);
    return count;
  }

  void _changed() {
    _dueCache = null;
    notifyListeners();
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Reads the decks, unless that was already done for this notes folder.
  Future<void> load() => _locked(_ensureLoaded);

  static File _file(String id) => FileManager.getFile('/${deckFilePath(id)}');

  Future<Map<String, FlashcardDeck>> _ensureLoaded() async {
    final root = FileManager.documentsDirectory;
    if (_decks case final decks? when _loadedFrom == root) return decks;

    debugLoads++;
    final decks = <String, FlashcardDeck>{};
    final problems = <DeckProblem>[];
    final folder = Directory('$root/$flashcardsFolder');
    if (folder.existsSync()) {
      await for (final entity in folder.list(followLinks: false)) {
        if (entity is! File) continue;
        final fileName = entity.uri.pathSegments.last;
        final id = deckIdOf('$flashcardsFolder/$fileName');
        // e.g. the temporary file of a change that wasn't finished
        if (id == null) continue;
        try {
          decks[id] = _decode(id, await entity.readAsBytes());
        } catch (e) {
          // The message could contain the text of a card
          log.severe('Failed to read the deck $fileName: ${e.runtimeType}');
          problems.add((
            fileName: fileName,
            isNewerVersion: e is NewerDeckException,
          ));
        }
      }
    }
    _decks = decks;
    _problems = problems;
    _loadedFrom = root;
    _changed();
    return decks;
  }

  static FlashcardDeck _decode(String id, List<int> bytes) =>
      .fromJson(id, jsonDecode(utf8.decode(bytes)));

  Future<void> _writeBytes(String id, List<int> bytes) async {
    final file = _file(id);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    debugBeforeRename?.call();
    await temp.rename(file.path);
  }

  Future<void> _write(FlashcardDeck deck) =>
      _writeBytes(deck.id, utf8.encode(jsonEncode(deck.toJson())));

  static String _newId() {
    while (true) {
      final id = newFlashcardId();
      if (!_file(id).existsSync()) return id;
    }
  }

  /// Saves what [change] makes of the deck. It isn't saved if [change] throws
  /// or returns the same deck.
  Future<FlashcardDeck> update(
    String id,
    FlashcardDeck Function(FlashcardDeck deck) change,
  ) => _locked(() async {
    final deck = (await _ensureLoaded())[id];
    if (deck == null) throw const DeckMissingException();
    return _save(deck, change(deck));
  });

  /// Like [update], but makes a new deck if there is none called [name].
  Future<FlashcardDeck> updateByName(
    String name,
    FlashcardDeck Function(FlashcardDeck deck) change,
  ) => _locked(() async {
    await _ensureLoaded();
    final deck =
        findByName(name) ?? FlashcardDeck(id: _newId(), name: name.trim());
    return _save(deck, change(deck));
  });

  Future<FlashcardDeck> _save(FlashcardDeck old, FlashcardDeck changed) async {
    if (identical(old, changed)) return old;
    await _write(changed);
    _decks![changed.id] = changed;
    _changed();
    return changed;
  }

  /// Returns null if there's already a deck with this name.
  Future<FlashcardDeck?> create(String name) => _locked(() async {
    final decks = await _ensureLoaded();
    if (findByName(name) != null) return null;
    final deck = FlashcardDeck(id: _newId(), name: name.trim());
    await _write(deck);
    decks[deck.id] = deck;
    _changed();
    return deck;
  });

  Future<void> delete(String id) => _locked(() async {
    final decks = await _ensureLoaded();
    if (!decks.containsKey(id)) return;
    final file = _file(id);
    if (file.existsSync()) await file.delete();
    final temp = File('${file.path}.tmp');
    if (temp.existsSync()) await temp.delete();
    decks.remove(id);
    _changed();
  });

  /// Adds the deck in [bytes], the contents of a deck file from a backup.
  ///
  /// Never replaces a deck: if there is one with the same ID but other cards
  /// or progress, the one from the backup is added as a copy.
  Future<({String name, DeckRestoreResult result})> addFromBackup(
    String id,
    List<int> bytes,
  ) => _locked(() async {
    final decks = await _ensureLoaded();
    FlashcardDeck? deck;
    var isNewerVersion = false;
    try {
      deck = _decode(id, bytes);
    } catch (e) {
      isNewerVersion = e is NewerDeckException;
      // It was damaged when it was backed up. Restored anyway, as there may
      // be something to save by hand.
      log.warning('A deck in the backup is unreadable: ${e.runtimeType}');
    }
    final name = deck?.name ?? id;

    var target = id;
    for (var i = 1; _file(target).existsSync(); i++) {
      if (_haveSameContents(await _file(target).readAsBytes(), bytes)) {
        return (name: name, result: DeckRestoreResult.identical);
      }
      // Always the same for these contents, so that restoring them again
      // finds the copy
      final hash = sha256.convert([...utf8.encode('$id $i '), ...bytes]);
      target = '$hash'.substring(0, 32);
    }

    if (deck == null) {
      await _writeBytes(target, bytes);
      _problems = [
        ..._problems,
        (fileName: '$target.json', isNewerVersion: isNewerVersion),
      ];
    } else {
      final restored = _withId(target, _withFreeName(deck));
      await _write(restored);
      decks[target] = restored;
    }
    _changed();
    return (
      name: name,
      result: target == id ? DeckRestoreResult.added : DeckRestoreResult.copied,
    );
  });

  static FlashcardDeck _withId(String id, FlashcardDeck deck) =>
      .fromJson(id, jsonDecode(jsonEncode(deck.toJson())));

  FlashcardDeck _withFreeName(FlashcardDeck deck) {
    var name = deck.name;
    for (var i = 2; findByName(name) != null; i++) {
      name = '${deck.name} ($i)';
    }
    return deck.copyWith(name: name);
  }

  /// Whether both files have the same cards and progress. A copy has another
  /// name, so names don't count.
  static bool _haveSameContents(List<int> a, List<int> b) {
    if (const ListEquality<int>().equals(a, b)) return true;
    try {
      final contents = [
        for (final bytes in [a, b])
          (jsonDecode(utf8.decode(bytes)) as Map)..remove('name'),
      ];
      return const DeepCollectionEquality().equals(contents[0], contents[1]);
    } catch (_) {
      return false;
    }
  }

  /// Forgets everything, like a restart of the app.
  @visibleForTesting
  void resetForTest() {
    _decks = null;
    _problems = const [];
    _loadedFrom = null;
    _dueCache = null;
    debugLoads = 0;
    debugBeforeRename = null;
    // Futures made in a widget test never complete for the next one
    _queue = Future.value();
  }
}
