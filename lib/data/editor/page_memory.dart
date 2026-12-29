import 'dart:math';

import 'package:saber/data/editor/page.dart';

/// Limits the memory used by the pages that aren't on screen.
///
/// Their widgets and PDF images are already gone, but the outlines of their
/// strokes stay, which are several times larger than the strokes themselves.
abstract class PageMemory {
  /// The number of outline points to keep, at roughly 80 bytes each
  /// (see `test/page_memory_test.dart`). This is enough for about
  /// 15 full pages of handwriting, or many more annotated ones.
  static const maxOutlineLength = 800 * 1000;

  /// Pages this close to a visible page always keep their outlines.
  static const defaultMargin = 2;

  /// Keeps the outlines of the pages closest to the visible pages [first] to
  /// [last], up to [limit] points, and drops the others.
  static void trim(
    List<EditorPage> pages, {
    required int first,
    required int last,
    int margin = defaultMargin,
    int limit = maxOutlineLength,
  }) {
    var total = 0;
    void visit(int index, int distance) {
      if (index < 0 || index >= pages.length) return;
      final strokes = pages[index].strokes;
      if (distance > margin && total >= limit) {
        for (final stroke in strokes) stroke.dropCachedOutlines();
      } else {
        for (final stroke in strokes) total += stroke.cachedOutlineLength;
      }
    }

    for (var i = first; i <= last; i++) visit(i, 0);
    final furthest = max(first, pages.length - 1 - last);
    for (var distance = 1; distance <= furthest; distance++) {
      visit(last + distance, distance);
      visit(first - distance, distance);
    }
  }
}
