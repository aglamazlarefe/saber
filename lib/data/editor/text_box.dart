import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sbn/font_fallbacks.dart';

/// A movable box of plain text on a page, with one style for the whole box.
///
/// Instances are immutable, so the editor history can keep them as snapshots.
@immutable
class TextBox {
  const new({
    required this.id,
    required this.position,
    required this.width,
    this.text = '',
    required this.fontSize,
    this.color = defaultColor,
    this.bold = false,
  });

  static const defaultColor = Color(0xFF000000);
  static const minWidth = 100.0;
  static const minFontSize = 12.0;
  static const maxFontSize = 160.0;

  /// Same proportion of text size to line height as Quill paragraphs.
  static const _fontScale = 0.7;
  static const lineFactor = 1 / _fontScale;

  /// Width that a [TextField] reserves for its cursor.
  /// Plain text leaves the same gap so both wrap identically.
  static const cursorMargin = 3.0;

  static double defaultFontSize(int lineHeight) =>
      (lineHeight * _fontScale).clamp(minFontSize, maxFontSize);

  /// Unique within its page.
  final int id;

  /// The top left corner, in page coordinates.
  final Offset position;
  final double width;
  final String text;
  final double fontSize;

  /// The color on a light page. It is inverted along with the page.
  final Color color;
  final bool bold;

  /// Blank boxes are never saved.
  bool get isBlank => text.trim().isEmpty;

  TextStyle textStyle(Color displayColor) => TextStyle(
    inherit: false,
    fontFamily: 'Neucha',
    fontFamilyFallback: saberHandwritingFontFallbacks,
    fontSize: fontSize,
    height: lineFactor,
    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    color: displayColor,
    textBaseline: TextBaseline.alphabetic,
    decoration: TextDecoration.none,
  );

  StrutStyle get strutStyle =>
      StrutStyle.fromTextStyle(textStyle(color), forceStrutHeight: true);

  double measureHeight() {
    final painter = TextPainter(
      text: TextSpan(text: text.isEmpty ? ' ' : text, style: textStyle(color)),
      strutStyle: strutStyle,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: max(0, width - cursorMargin));
    final height = painter.height;
    painter.dispose();
    return height;
  }

  /// The area covered by this box, in page coordinates.
  Rect get rect => position & Size(width, measureHeight());

  TextBox copyWith({
    int? id,
    Offset? position,
    double? width,
    String? text,
    double? fontSize,
    Color? color,
    bool? bold,
  }) => TextBox(
    id: id ?? this.id,
    position: position ?? this.position,
    width: width ?? this.width,
    text: text ?? this.text,
    fontSize: fontSize ?? this.fontSize,
    color: color ?? this.color,
    bold: bold ?? this.bold,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'x': position.dx,
    'y': position.dy,
    'w': width,
    't': text,
    's': fontSize,
    'c': color.toARGB32(),
    if (bold) 'b': true,
  };

  /// Reads a list of boxes, skipping anything that isn't a box with text.
  /// Missing or odd values are replaced with defaults.
  static List<TextBox> parseList(Object? json) {
    if (json is! List) return [];
    final boxes = <TextBox>[];
    var nextId = 0;
    for (final entry in json) {
      if (entry is! Map) continue;

      final text = entry['t'];
      if (text is! String || text.trim().isEmpty) continue;

      var id = _parseInt(entry['id']) ?? nextId;
      if (boxes.any((box) => box.id == id)) id = nextId;
      nextId = max(nextId, id + 1);

      final color = _parseInt(entry['c']);
      boxes.add(
        TextBox(
          id: id,
          position: Offset(
            _parseDouble(entry['x']) ?? 0,
            _parseDouble(entry['y']) ?? 0,
          ),
          width: max(minWidth, _parseDouble(entry['w']) ?? 400),
          text: text,
          fontSize: (_parseDouble(entry['s']) ?? 28).clamp(
            minFontSize,
            maxFontSize,
          ),
          color: color != null ? Color(color) : defaultColor,
          bold: entry['b'] == true,
        ),
      );
    }
    return boxes;
  }

  static int? _parseInt(Object? value) => switch (value) {
    final int value => value,
    final Int64 value => value.toInt(),
    _ => null,
  };

  static double? _parseDouble(Object? value) {
    final number = switch (value) {
      final num value => value.toDouble(),
      final Int64 value => value.toDouble(),
      _ => null,
    };
    return (number?.isFinite ?? false) ? number : null;
  }
}
