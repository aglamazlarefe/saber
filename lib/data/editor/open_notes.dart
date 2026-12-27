import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:vector_math/vector_math_64.dart' show Matrix4;

/// A note that has a tab open in the editor.
class OpenNote {
  new(this.path);

  /// The file path without the `.sbn2` extension, e.g. `/folder/Note`.
  String path;

  /// The title shown in the tab.
  String get title => p.basename(path);

  /// The scroll and zoom to restore when this tab is activated again.
  Matrix4? viewport;
}

/// The notes open in tabs during this app session.
///
/// Only the active note is loaded into an editor; the others are stored here
/// as paths, so each one is read from disk again when it is activated.
class OpenNotes extends ChangeNotifier {
  new _();

  static final instance = OpenNotes._();

  final List<OpenNote> _notes = [];
  String? _activePath;

  List<OpenNote> get notes => List.unmodifiable(_notes);

  String? get activePath => _activePath;

  OpenNote? get active {
    final path = _activePath;
    if (path == null) return null;
    return _find(path);
  }

  bool get isEmpty => _notes.isEmpty;

  bool contains(String path) => _find(path) != null;

  /// Returns the tab for [path], creating it if needed. A note is never open
  /// in two tabs.
  OpenNote open(String path) {
    var note = _find(path);
    if (note == null) {
      note = OpenNote(path);
      _notes.add(note);
      notifyListeners();
    }
    return note;
  }

  /// Makes [path] the active tab, if it is open.
  void activate(String path) {
    if (_activePath == path || _find(path) == null) return;
    _activePath = path;
    notifyListeners();
  }

  /// Removes the tab for [path]. If it was active, the next tab (or the
  /// previous one, if it was last) becomes active.
  void close(String path) {
    final index = _notes.indexWhere((note) => note.path == path);
    if (index == -1) return;
    _notes.removeAt(index);
    if (_activePath == path) {
      if (_notes.isEmpty) {
        _activePath = null;
      } else {
        _activePath = _notes[index.clamp(0, _notes.length - 1)].path;
      }
    }
    notifyListeners();
  }

  /// Follows a rename or move of an open note.
  void rename(String oldPath, String newPath) {
    if (oldPath == newPath) return;
    final note = _find(oldPath);
    if (note == null) return;
    // The file is now at newPath, so another tab there is a leftover
    // of a note that no longer exists.
    _notes.removeWhere((other) => other != note && other.path == newPath);
    if (_activePath == oldPath) _activePath = newPath;
    note.path = newPath;
    notifyListeners();
  }

  @visibleForTesting
  void clearForTest() {
    _notes.clear();
    _activePath = null;
  }

  OpenNote? _find(String path) {
    for (final note in _notes) {
      if (note.path == path) return note;
    }
    return null;
  }
}
