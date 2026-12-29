import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_bookmark.dart';
import 'package:saber/data/editor/text_box.dart';
import 'package:sbn/canvas_background_pattern.dart';
import 'package:sbn/change.dart';

class EditorHistory {
  static const maxHistoryLength = 100;

  /// A stack of the changes that have been made in the editor.
  /// The last element is used when undoing.
  ///
  /// See also: [_future]
  final List<Historic> _past = [];

  /// A stack of the changes that have been undone in the editor.
  /// The last element is used when redoing.
  ///
  /// See also: [_past]
  final List<Historic> _future = [];

  /// The last saved state in the history.
  /// This is used to determine whether an autosave is needed.
  Historic? _lastSaved;

  /// The number of changes that can't be undone, e.g. of the line height,
  /// and how many of them were saved.
  var _unrecordedChanges = 0, _savedUnrecordedChanges = 0;

  /// True if redo is possible.
  /// We don't directly clear [_future] because we sometimes need to
  /// reject strokes (i.e. accidental strokes when zooming).
  var _isRedoPossible = false;

  /// Removes an element from the [_past] stack,
  /// adds it to the [_future] stack, and returns it.
  ///
  /// Please check [canUndo] first: this method will
  /// throw an exception if there is nothing to undo.
  Historic undo() {
    if (_past.isEmpty) throw Exception('Nothing to undo');
    final item = _past.removeLast();
    _future.add(item);
    return item;
  }

  /// Removes an element from the [_future] stack,
  /// adds it to the [_past] stack, and returns it.
  ///
  /// Please check [canRedo] first: this method will
  /// throw an exception if there is nothing to redo.
  Historic redo() {
    if (_future.isEmpty) throw Exception('Nothing to redo');
    final item = _future.removeLast();
    _past.add(item);
    return item;
  }

  /// Allows you to see the last item in the [_past] stack
  /// without removing it.
  ///
  /// Please check [canUndo] first: this method will
  /// throw an exception if there is nothing to undo.
  Historic peekUndo() {
    if (_past.isEmpty) throw Exception('Nothing to undo');
    return _past.last;
  }

  /// Allows you to see the last item in the [_future] stack
  /// without removing it.
  ///
  /// Please check [canRedo] first: this method will
  /// throw an exception if there is nothing to redo.
  Historic peekRedo() {
    if (_future.isEmpty) throw Exception('Nothing to redo');
    return _future.last;
  }

  /// Adds an item to the [_past] stack.
  void recordChange(Historic item) {
    assert(
      item is! HistoricQuillReverseChange,
      'HistoricQuillReverseChange is just a hack to make undoing quill changes easier. It should just be recorded as a quill change.',
    );

    _past.add(item);
    if (_past.length > maxHistoryLength) _past.removeAt(0);
    _isRedoPossible = false;
  }

  /// Records [next] in place of [previous], if [previous] is the last change.
  /// Used to merge the keystrokes of a text box into one change.
  void recordOrReplace(Historic? previous, Historic next) {
    if (previous != null && _past.lastOrNull == previous) _past.removeLast();
    recordChange(next);
  }

  Historic? get lastChange => _past.lastOrNull;

  /// Marks the note as unsaved because of a change that can't be undone.
  void markUnrecordedChange() => _unrecordedChanges++;

  /// Identifies the current state, to be passed to [markAsSaved] later.
  (Historic?, int) get currentState => (lastChange, _unrecordedChanges);

  /// Marks [state] as the one that was saved to disk.
  /// Unlike [markLastChangeAsSaved], later changes stay unsaved.
  void markAsSaved((Historic?, int) state) {
    _lastSaved = state.$1;
    _savedUnrecordedChanges = state.$2;
  }

  /// Marks the last change as saved to disk.
  /// This does not modify the history stacks, but allows us to know
  /// whether the current state is saved or not.
  void markLastChangeAsSaved() => markAsSaved(currentState);

  /// Whether the current state is saved to disk.
  ///
  /// Note that this explicitly checks the last change in the history,
  /// not whether _past is empty. This is because _past items can be discarded
  /// if the history exceeds [maxHistoryLength].
  bool get isCurrentStateSaved {
    return _past.lastOrNull == _lastSaved &&
        _unrecordedChanges == _savedUnrecordedChanges;
  }

  /// Removes [item] if it's the last history item, e.g. due to a rejected
  /// stroke. Unlike [undo], it can't be redone.
  ///
  /// Returns whether [item] was removed.
  bool removeLast(Historic item) {
    if (!identical(_past.lastOrNull, item)) return false;
    _past.removeLast();
    return true;
  }

  /// Returns true if there is something to undo.
  bool get canUndo {
    return _past.isNotEmpty;
  }

  /// Returns true if there is something to redo.
  bool get canRedo {
    return _isRedoPossible && _future.isNotEmpty;
  }

  set canRedo(bool isRedoPossible) {
    _isRedoPossible = isRedoPossible;
  }

  void clearRedo() {
    _future.clear();
  }
}

/// A history item representing a change in the editor state.
///
/// Changes are undone and redone strictly in order, so when it's an item's
/// turn, the pages are where they were when it was recorded. Its page indices
/// are thus right again, and must not be changed in between. The same goes for
/// the page index of a stroke or image that is only in the history.
sealed class Historic {
  @protected
  const new();

  /// The reverse of this change,
  /// e.g. switching between [HistoricAdd] and [HistoricDelete].
  Historic reverse();
}

/// A stroke or image was drawn/added.
class const HistoricAdd({
  required final List<Stroke> strokes,
  required final List<EditorImage> images,
  final List<PlacedTextBox> textBoxes = const [],
}) extends Historic {
  @override
  HistoricDelete reverse() =>
      .new(strokes: strokes, images: images, textBoxes: textBoxes);
}

/// A stroke or image was erased/deleted.
class const HistoricDelete({
  required final List<Stroke> strokes,
  required final List<EditorImage> images,
  final List<PlacedTextBox> textBoxes = const [],
}) extends Historic {
  @override
  HistoricAdd reverse() =>
      .new(strokes: strokes, images: images, textBoxes: textBoxes);
}

/// A stroke or image was moved.
///
/// If [pageIndex] does not equal [prevPageIndex],
/// they were moved across pages.
class const HistoricMove({
  required final int pageIndex,
  required final int prevPageIndex,
  required final List<Stroke> strokes,
  required final List<EditorImage> images,
  required final Rect offset,
}) extends Historic {
  @override
  HistoricMove reverse() => .new(
    pageIndex: prevPageIndex,
    prevPageIndex: pageIndex,
    strokes: strokes,
    images: images,
    offset: .fromLTRB(-offset.left, -offset.top, -offset.right, -offset.bottom),
  );
}

/// A [page] was inserted at [pageIndex].
class const HistoricPageInsert({
  required final int pageIndex,
  required final EditorPage page,
}) extends Historic {
  @override
  HistoricPageDelete reverse() => .new(pageIndex: pageIndex, page: page);
}

/// The [page] at [pageIndex] was deleted.
class const HistoricPageDelete({
  required final int pageIndex,
  required final EditorPage page,
}) extends Historic {
  @override
  HistoricPageInsert reverse() => .new(pageIndex: pageIndex, page: page);
}

/// Multiple [pages] were inserted starting at [pageIndex].
class const HistoricMultiplePageInsert({
  required final int pageIndex,
  required final List<EditorPage> pages,
}) extends Historic {
  @override
  HistoricMultiplePageDelete reverse() =>
      .new(pageIndex: pageIndex, pages: pages);
}

/// Multiple [pages] were deleted starting at [pageIndex].
class const HistoricMultiplePageDelete({
  required final int pageIndex,
  required final List<EditorPage> pages,
}) extends Historic {
  @override
  HistoricMultiplePageInsert reverse() =>
      .new(pageIndex: pageIndex, pages: pages);
}

/// The page at [from] was moved to [to], e.g. in the page manager.
/// Not const, since [EditorHistory] compares items by identity.
class HistoricPageMove extends Historic {
  new({required this.from, required this.to});

  final int from;
  final int to;

  @override
  HistoricPageMove reverse() => .new(from: to, to: from);
}

/// The background image of the page at [pageIndex] was set, replaced, removed
/// or deleted. A background becomes a normal image when it's removed, and the
/// other way around, so this has all of the page's images too.
/// Not const, since [EditorHistory] compares items by identity.
class HistoricBackgroundImageChange extends Historic {
  new({required this.pageIndex, required this.before, required this.after});

  final int pageIndex;
  final PageImages before;
  final PageImages after;

  @override
  HistoricBackgroundImageChange reverse() =>
      .new(pageIndex: pageIndex, before: after, after: before);
}

/// The images of a page.
typedef PageImages = ({EditorImage? background, List<EditorImage> images});

/// A change in the Quill text editor.
class const HistoricQuillChange({
  required final int pageIndex,
  required final DocChange quillChange,
}) extends Historic {
  @override
  HistoricQuillReverseChange reverse() =>
      .new(pageIndex: pageIndex, quillChange: quillChange);
}

/// A reversed change in the Quill text editor.
///
/// The [quillChange] is equivalent to the non-reversed class' [quillChange].
/// This class is just a hack to make interfacing with Quill easier.
class const HistoricQuillReverseChange({
  required final int pageIndex,
  required final DocChange quillChange,
}) extends Historic {
  @override
  HistoricQuillChange reverse() =>
      .new(pageIndex: pageIndex, quillChange: quillChange);
}

/// Some strokes' colors were changed.
class const HistoricColorChange({
  required final int pageIndex,
  required final Map<Stroke, Change<Color>> colorChanges,
}) extends Historic {
  @override
  HistoricColorChange reverse() => .new(
    pageIndex: pageIndex,
    colorChanges: colorChanges.map(
      (key, value) => MapEntry(key, value.reverse()),
    ),
  );
}

/// A page's background pattern was changed.
class const HistoricBackgroundPatternChange({
  required final int pageIndex,
  required final Change<CanvasBackgroundPattern> change,
}) extends Historic {
  @override
  HistoricBackgroundPatternChange reverse() =>
      .new(pageIndex: pageIndex, change: change.reverse());
}

/// A text box and where it was.
typedef PlacedTextBox = ({EditorPage page, int pageIndex, TextBox box});

/// A text box was created, edited, moved, resized, restyled or deleted.
///
/// [before] is null if the box was created, [after] if it was deleted.
/// Not const, since [EditorHistory] compares items by identity.
class HistoricTextBoxChange extends Historic {
  new({
    required this.page,
    required this.pageIndex,
    required this.id,
    required this.before,
    required this.after,
  });

  final EditorPage page;
  final int pageIndex;
  final int id;
  final TextBox? before;
  final TextBox? after;

  @override
  HistoricTextBoxChange reverse() => .new(
    page: page,
    pageIndex: pageIndex,
    id: id,
    before: after,
    after: before,
  );
}

/// A page's bookmark was added, renamed or removed.
/// Not const, since [EditorHistory] compares items by identity.
class HistoricBookmarkChange extends Historic {
  new({required this.page, required this.before, required this.after});

  final EditorPage page;
  final PageBookmark? before;
  final PageBookmark? after;

  @override
  HistoricBookmarkChange reverse() =>
      .new(page: page, before: after, after: before);
}

/// Strokes to put back into a page's stroke list at [index].
typedef StrokeInsertion = ({int index, List<Stroke> strokes});

/// One drag of the partial eraser: each of [removed] was cut into the pieces
/// in [added], and [indices] and [counts] say where each one was.
///
/// [indices] are the positions of [removed] in their page before the drag.
/// [counts] are how many strokes of [added] came from each of [removed]
/// (0 if it was erased entirely). [added] is in the same order as [removed].
class HistoricReplace extends Historic {
  new({
    required this.removed,
    required this.added,
    required this.indices,
    required this.counts,
  }) : _isRedo = false;

  new _redo(HistoricReplace undo)
    : removed = undo.removed,
      added = undo.added,
      indices = undo.indices,
      counts = undo.counts,
      _isRedo = true;

  final List<Stroke> removed;
  final List<Stroke> added;
  final List<int> indices;
  final List<int> counts;

  /// Whether this is the redo direction, i.e. the pieces are shown.
  final bool _isRedo;

  /// The strokes to take out of their pages before [insertions] are applied.
  List<Stroke> get toRemove => _isRedo ? removed : added;

  /// The strokes to insert, in order, after [toRemove] has been taken out.
  List<StrokeInsertion> get insertions {
    final result = <StrokeInsertion>[];
    if (!_isRedo) {
      for (int i = 0; i < removed.length; i++) {
        result.add((index: indices[i], strokes: [removed[i]]));
      }
      return result;
    }

    // Earlier originals are replaced by their pieces, so later indices shift.
    int offset = 0;
    int shift = 0;
    for (int i = 0; i < removed.length; i++) {
      result.add((
        index: indices[i] + shift,
        strokes: added.sublist(offset, offset + counts[i]),
      ));
      offset += counts[i];
      shift += counts[i] - 1;
    }
    return result;
  }

  @override
  HistoricReplace reverse() => _isRedo
      ? HistoricReplace(
          removed: removed,
          added: added,
          indices: indices,
          counts: counts,
        )
      : HistoricReplace._redo(this);
}
