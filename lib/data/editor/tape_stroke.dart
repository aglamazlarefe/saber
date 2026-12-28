import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:sbn/has_size.dart';

/// Lets menus cover or reveal all tapes of a note.
typedef TapeActions = ({
  bool Function() hasTapes,
  void Function({required bool revealed}) setRevealed,
});

/// An opaque strip that hides what is below it until it's tapped.
///
/// Tapes are kept with the other strokes of a page, so that erasing, undoing
/// and moving them works the same, but they are saved separately (see
/// `EditorPage.toJson`) since older versions would turn them into ink.
class TapeStroke extends Stroke {
  new({
    required Color color,
    required super.pageIndex,
    required super.page,
    required this._start,
    required this._end,
    required double thickness,
  }) : super(
         color: color.withAlpha(255),
         pressureEnabled: false,
         options: StrokeOptions(size: thickness, isComplete: true),
         toolId: .tape,
       );

  static const minThickness = 10.0;
  static const maxThickness = 150.0;
  static const defaultThickness = 40.0;
  static const defaultColor = Color(0xFFFFE082);

  /// Shorter tapes are treated as accidental.
  static const minLength = 10.0;

  /// The ends of the line in the middle of the strip.
  Offset _start, _end;
  Offset get start => _start;
  Offset get end => _end;
  set end(Offset end) {
    _end = end;
    markPolygonNeedsUpdating();
  }

  double get thickness => options.size;

  /// Whether the content below is shown. This is never saved.
  var revealed = false;

  /// Tapes are always opaque.
  @override
  set color(Color color) => super.color = color.withAlpha(255);

  Offset get _along {
    final axis = _end - _start;
    return axis == .zero ? const Offset(1, 0) : axis / axis.distance;
  }

  List<Offset> get _corners {
    final along = _along;
    final side = Offset(-along.dy, along.dx) * (thickness / 2);
    return [_start + side, _end + side, _end - side, _start - side];
  }

  /// The distance from [position] to the strip, which is 0 within it.
  double distanceTo(Offset position) {
    final along = _along;
    final local = position - _start;
    final x = local.dx * along.dx + local.dy * along.dy;
    final y = local.dy * along.dx - local.dx * along.dy;
    return Offset(
      max(0, max(-x, x - (_end - _start).distance)),
      max(0, y.abs() - thickness / 2),
    ).distance;
  }

  bool contains(Offset position) => distanceTo(position) == 0;

  /// Whether the strip is within [radius] of the line between [from] and [to].
  bool isNear(Offset from, Offset to, double radius) {
    final steps = max(1, ((to - from).distance / max(1, radius)).ceil());
    for (var i = 0; i <= steps; i++) {
      if (distanceTo(Offset.lerp(from, to, i / steps)!) <= radius) return true;
    }
    return false;
  }

  @override
  bool get isEmpty => (_end - _start).distance < minLength;
  @override
  int get length => 32;

  /// Points around the edge of the strip.
  @override
  List<Offset> getPolygon({required StrokeQuality quality}) {
    final corners = _corners;
    final perSide = length ~/ corners.length;
    return [
      for (var side = 0; side < corners.length; side++)
        for (var i = 0; i < perSide; i++)
          Offset.lerp(
            corners[side],
            corners[(side + 1) % corners.length],
            i / perSide,
          )!,
    ];
  }

  @override
  Path getPath(List<Offset> polygon, {bool smooth = true}) =>
      Path()..addPolygon(_corners, true);

  @override
  Path get livePath => highQualityPath;

  @override
  double get maxY => _corners.map((corner) => corner.dy).reduce(max);

  @override
  void shift(Offset offset) {
    _start += offset;
    _end += offset;
    super.shift(offset);
  }

  @override
  void optimisePoints({double thresholdMultiplier = 0}) {
    // no-op
  }

  /// The copy is covered.
  @override
  TapeStroke copy() => TapeStroke(
    color: color,
    pageIndex: pageIndex,
    page: page,
    start: _start,
    end: _end,
    thickness: thickness,
  );

  @override
  Map<String, dynamic> toJson() => {
    'x1': _start.dx,
    'y1': _start.dy,
    'x2': _end.dx,
    'y2': _end.dy,
    'w': thickness,
    'c': color.toARGB32(),
  };

  /// Reads a list of tapes, skipping anything without a usable position.
  /// Other missing or odd values are replaced with defaults.
  ///
  /// Their [pageIndex] is set later by `EditorCoreInfo`.
  static List<TapeStroke> parseList(Object? json, {required HasSize page}) {
    if (json is! List) return [];
    final tapes = <TapeStroke>[];
    for (final entry in json) {
      if (entry is! Map) continue;
      final x1 = _parseDouble(entry['x1']);
      final y1 = _parseDouble(entry['y1']);
      final x2 = _parseDouble(entry['x2']);
      final y2 = _parseDouble(entry['y2']);
      if (x1 == null || y1 == null || x2 == null || y2 == null) continue;

      final tape = TapeStroke(
        color: switch (entry['c']) {
          final int value => Color(value),
          final Int64 value => Color(value.toInt()),
          _ => defaultColor,
        },
        pageIndex: 0,
        page: page,
        start: Offset(x1, y1),
        end: Offset(x2, y2),
        thickness: (_parseDouble(entry['w']) ?? defaultThickness).clamp(
          minThickness,
          maxThickness,
        ),
      );
      if (!tape.isEmpty) tapes.add(tape);
    }
    return tapes;
  }

  static double? _parseDouble(Object? value) {
    final number = switch (value) {
      final num value => value.toDouble(),
      final Int64 value => value.toDouble(),
      _ => null,
    };
    return (number?.isFinite ?? false) ? number : null;
  }
}
