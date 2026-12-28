import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_circle_stroke.dart';
import 'package:saber/components/canvas/_rectangle_stroke.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/tape_stroke.dart';

/// Erases parts of strokes. Erasing part of a stroke leaves the pieces
/// that remain. One [PartialEraser] is used for one drag.
class PartialEraser {
  new(this.radius, {this.filter});

  /// The radius of the eraser, in page coordinates.
  final double radius;

  /// Only strokes for which this returns true can be erased.
  final bool Function(Stroke stroke)? filter;

  /// The page's strokes, which [erase] changes in place.
  List<Stroke>? _strokes;

  /// The positions of the page's strokes before this drag.
  Map<Stroke, int> _beforeIndex = {};

  /// Strokes that existed before this drag and have been cut.
  final _removed = <Stroke>[];

  /// The pieces currently in the page, mapped to the stroke they came from.
  final _originOf = <Stroke, Stroke>{};

  final _cache = <Stroke, _Cache>{};

  /// Erases everything within [radius] of the segment from [from] to [to].
  /// Strokes that are cut are replaced in place by their pieces.
  ///
  /// Returns true if any stroke changed.
  bool erase(Offset from, Offset to, List<Stroke> strokes) {
    assert(
      _strokes == null || identical(_strokes, strokes),
      'A PartialEraser must only be used on one page',
    );
    if (_strokes == null) {
      _strokes = strokes;
      _beforeIndex = {for (final (i, stroke) in strokes.indexed) stroke: i};
    }

    final filter = this.filter;
    final box = Rect.fromPoints(from, to).inflate(radius);
    var changed = false;
    for (int i = 0; i < strokes.length; i++) {
      final stroke = strokes[i];
      if (filter != null && !filter(stroke)) continue;

      final cache = _cacheOf(stroke);
      if (cache == null || !cache.bounds.overlaps(box)) continue;
      cache.points ??= cache.isShape ? null : _bakedPoints(stroke);

      final pieces = _cut(stroke, cache, from, to);
      if (pieces == null) continue;

      changed = true;
      final origin = _originOf.remove(stroke);
      if (origin == null) _removed.add(stroke);
      for (final piece in pieces) {
        _originOf[piece] = origin ?? stroke;
      }
      strokes.removeAt(i);
      strokes.insertAll(i, pieces);
      i += pieces.length - 1;
    }
    return changed;
  }

  /// Returns the strokes that were cut during this drag, in drawing order,
  /// and the pieces that replaced them and are still in the page.
  ///
  /// A stroke cut several times appears once, as the original.
  ({List<Stroke> removed, List<Stroke> added}) finish() {
    final removed = [..._removed]
      ..sort((a, b) => _beforeIndex[a]!.compareTo(_beforeIndex[b]!));
    final strokes = _strokes ?? const <Stroke>[];
    final added = [
      for (final stroke in strokes)
        if (_originOf.containsKey(stroke)) stroke,
    ];
    return (removed: removed, added: added);
  }

  /// The history item for this drag. Call after [erase] and [finish].
  HistoricReplace toHistoric() {
    final result = finish();
    final countOf = <Stroke, int>{};
    for (final origin in _originOf.values) {
      countOf[origin] = (countOf[origin] ?? 0) + 1;
    }
    return HistoricReplace(
      removed: result.removed,
      added: result.added,
      indices: [for (final stroke in result.removed) _beforeIndex[stroke]!],
      counts: [for (final stroke in result.removed) countOf[stroke] ?? 0],
    );
  }

  _Cache? _cacheOf(Stroke stroke) {
    final cached = _cache[stroke];
    if (cached != null) return cached;

    final cache = _computeCache(stroke);
    if (cache != null) _cache[stroke] = cache;
    return cache;
  }

  /// Only the bounds are computed here, since most strokes are not touched.
  /// Streamline only moves points between earlier and later raw points,
  /// so the raw bounds contain the drawn points too.
  _Cache? _computeCache(Stroke stroke) {
    if (stroke is CircleStroke ||
        stroke is RectangleStroke ||
        stroke is TapeStroke) {
      final outline = stroke.lowQualityPolygon;
      if (outline.isEmpty) return null;
      return _Cache(
        bounds: _boundsOf(outline).inflate(stroke.options.size),
        isShape: true,
      );
    }

    final points = _pointsOf(stroke).where((point) => point.isFinite);
    if (points.isEmpty) return null;
    return _Cache(
      bounds: _boundsOf(points.toList()).inflate(stroke.options.size),
      isShape: false,
    );
  }

  /// The points that are drawn for [stroke], with streamline applied.
  ///
  /// Pieces are drawn from these points without streamline,
  /// so that they keep the same shape as the original.
  List<PointVector> _bakedPoints(Stroke stroke) {
    // Complete strokes store their simulated pressure in the points
    // the first time they are drawn, so this must come before reading them.
    stroke.highQualityPolygon;
    return [
      for (final point in getStrokePoints(
        _pointsOf(stroke),
        options: stroke.options,
      ))
        if (point.point.isFinite) point.point,
    ];
  }

  /// Returns the pieces left after erasing from [stroke],
  /// an empty list if it is erased entirely,
  /// or null if the eraser does not touch it.
  List<Stroke>? _cut(Stroke stroke, _Cache cache, Offset from, Offset to) {
    if (stroke is TapeStroke) {
      return stroke.isNear(from, to, radius) ? const [] : null;
    }
    if (cache.isShape) {
      // Circles and rectangles are erased whole if the eraser touches them.
      final outline = stroke.lowQualityPolygon;
      final reach = radius + stroke.options.size / 2;
      for (int i = 0; i < outline.length; i++) {
        final next = outline[(i + 1) % outline.length];
        if (_capsuleRange(outline[i], next, from, to, reach) != null) {
          return const [];
        }
      }
      return null;
    }

    final points = cache.points!;
    final runs = <_Run>[];
    var touched = false;
    _Run? open;
    for (int i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final reach = radius + max(_radiusAt(stroke, a), _radiusAt(stroke, b));
      final range = _capsuleRange(a, b, from, to, reach);

      if (range == null) {
        (open ??= _Run([a], cutStart: i > 0)).points.add(b);
        continue;
      }

      touched = true;
      final (t0, t1) = range;
      if (t0 > 0 || open != null) {
        open ??= _Run([a], cutStart: i > 0);
        open.points.add(t0 > 0 ? _lerpPoint(a, b, t0) : a);
        open.cutEnd = true;
        runs.add(open);
        open = null;
      }
      if (t1 < 1) {
        open = _Run([_lerpPoint(a, b, t1), b], cutStart: true);
      }
    }
    if (!touched) return null;
    if (open != null) runs.add(open);

    final minLength = stroke.options.size / 2;
    return [
      for (final run in runs)
        if (run.points.length >= 2 && _length(run.points) >= minLength)
          _pieceOf(stroke, run),
    ];
  }

  /// A stroke that is drawn from [run]'s points, like [original] was.
  Stroke _pieceOf(Stroke original, _Run run) {
    final options = original.options;
    final piece = Stroke(
      color: original.color,
      pressureEnabled: original.pressureEnabled,
      options: options.copyWith(
        streamline: 0,
        simulatePressure: false,
        start: _endOptions(options.start, cut: run.cutStart),
        end: _endOptions(options.end, cut: run.cutEnd),
      ),
      pageIndex: original.pageIndex,
      page: original.page,
      toolId: original.toolId,
    );
    for (final point in run.points) {
      piece.addPoint(point, point.pressure);
    }
    _cache[piece] = _Cache(
      bounds: _boundsOf(run.points).inflate(options.size),
      isShape: false,
      points: run.points,
    );
    return piece;
  }

  /// Ends that were cut are not tapered, since they are not the stroke's end.
  static StrokeEndOptions _endOptions(
    StrokeEndOptions end, {
    required bool cut,
  }) => end.copyWith(
    customTaper: end.customTaper,
    taperEnabled: cut ? false : null,
  );

  /// The distance from the centreline to the edge of the stroke at [point].
  /// Matches the radius used by perfect_freehand, without easing.
  static double _radiusAt(Stroke stroke, PointVector point) {
    final options = stroke.options;
    final pressure = point.pressure ?? 0.5;
    return max(0.0, options.size * (0.5 - options.thinning * (pressure - 0.5)));
  }

  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
  static List<PointVector> _pointsOf(Stroke stroke) => stroke.points;

  /// The raw points of [stroke], for tests.
  @visibleForTesting
  static List<PointVector> pointsOf(Stroke stroke) => _pointsOf(stroke);
}

class _Cache {
  new({required this.bounds, required this.isShape, this.points});

  /// The area that the stroke can reach, including its width.
  final Rect bounds;

  /// Circles, rectangles and tapes are erased whole, so they have no points.
  final bool isShape;

  /// The points drawn for the stroke. Set once the stroke is first touched.
  List<PointVector>? points;
}

class _Run {
  new(this.points, {required this.cutStart});

  final List<PointVector> points;

  /// Whether the first point is a cut, rather than the stroke's start.
  final bool cutStart;

  /// Whether the last point is a cut, rather than the stroke's end.
  var cutEnd = false;
}

PointVector _lerpPoint(PointVector a, PointVector b, double t) {
  final pa = a.pressure ?? 0.5;
  final pb = b.pressure ?? 0.5;
  return PointVector(
    a.x + (b.x - a.x) * t,
    a.y + (b.y - a.y) * t,
    pa + (pb - pa) * t,
  );
}

double _length(List<PointVector> points) {
  var length = 0.0;
  for (int i = 1; i < points.length; i++) {
    length += (points[i] - points[i - 1]).distance;
  }
  return length;
}

Rect _boundsOf(List<Offset> points) {
  var left = double.infinity;
  var top = double.infinity;
  var right = -double.infinity;
  var bottom = -double.infinity;
  for (final point in points) {
    left = min(left, point.dx);
    top = min(top, point.dy);
    right = max(right, point.dx);
    bottom = max(bottom, point.dy);
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

/// The part of the segment [a]→[b] (as fractions 0..1) within [reach]
/// of the segment [from]→[to], or null if there is none.
(double, double)? _capsuleRange(
  Offset a,
  Offset b,
  Offset from,
  Offset to,
  double reach,
) {
  final ranges = [
    _discRange(a, b, from, reach),
    _discRange(a, b, to, reach),
    _stripRange(a, b, from, to, reach),
  ];
  double? low, high;
  for (final range in ranges) {
    if (range == null) continue;
    low = min(low ?? range.$1, range.$1);
    high = max(high ?? range.$2, range.$2);
  }
  return low == null ? null : (low, high!);
}

/// The part of the segment [a]→[b] within [reach] of [center].
(double, double)? _discRange(Offset a, Offset b, Offset center, double reach) {
  final d = b - a;
  final f = a - center;
  final qa = d.dx * d.dx + d.dy * d.dy;
  final qc = f.dx * f.dx + f.dy * f.dy - reach * reach;
  if (qa == 0) return qc <= 0 ? (0.0, 1.0) : null;

  final qb = 2 * (f.dx * d.dx + f.dy * d.dy);
  final discriminant = qb * qb - 4 * qa * qc;
  if (discriminant < 0) return null;

  final root = sqrt(discriminant);
  final t0 = (-qb - root) / (2 * qa);
  final t1 = (-qb + root) / (2 * qa);
  if (t1 < 0 || t0 > 1) return null;
  return (max(t0, 0.0), min(t1, 1.0));
}

/// The part of the segment [a]→[b] within [reach] of the segment
/// [from]→[to], excluding the round ends. See [_discRange].
(double, double)? _stripRange(
  Offset a,
  Offset b,
  Offset from,
  Offset to,
  double reach,
) {
  final axis = to - from;
  final length = axis.distance;
  if (length == 0) return null;

  final along = axis / length;
  final across = Offset(-along.dy, along.dx);
  final f = a - from;
  final d = b - a;

  var low = 0.0;
  var high = 1.0;
  // Keeps the fractions where lo <= alpha + beta * t <= hi.
  bool clip(double alpha, double beta, double lo, double hi) {
    if (beta.abs() < 1e-12) return alpha >= lo && alpha <= hi;
    var t0 = (lo - alpha) / beta;
    var t1 = (hi - alpha) / beta;
    if (t0 > t1) (t0, t1) = (t1, t0);
    low = max(low, t0);
    high = min(high, t1);
    return low <= high;
  }

  final inside =
      clip(
        f.dx * along.dx + f.dy * along.dy,
        d.dx * along.dx + d.dy * along.dy,
        0,
        length,
      ) &&
      clip(
        f.dx * across.dx + f.dy * across.dy,
        d.dx * across.dx + d.dy * across.dy,
        -reach,
        reach,
      );
  return inside ? (low, high) : null;
}

/// The points of [stroke] for tests.
@visibleForTesting
List<PointVector> pointsOfStroke(Stroke stroke) =>
    PartialEraser.pointsOf(stroke);
