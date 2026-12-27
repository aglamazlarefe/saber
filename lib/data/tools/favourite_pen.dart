import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:sbn/tool_id.dart';

/// A pen saved to the favourites bar: its type, size, color and opacity.
@immutable
class FavouritePen {
  const new({required this.toolId, required this.size, required this.color});

  new of(Pen pen)
    : toolId = pen.toolId,
      size = pen.options.size,
      color = pen.color;

  final ToolId toolId;
  final double size;
  final Color color;

  static const _factories = <ToolId, Pen Function()>{
    .ballpointPen: Pen.ballpointPen,
    .fountainPen: Pen.fountainPen,
    .feltTipPen: Pen.feltTipPen,
    .brushPen: Pen.brushPen,
  };

  static bool supports(Pen pen) => _factories.containsKey(pen.toolId);

  /// The saved favourites, ignoring invalid entries.
  static List<FavouritePen> get all => [
    for (final string in stows.favouritePens.value) ?tryDecode(string),
  ];

  static void add(FavouritePen favourite) {
    if (all.contains(favourite)) return;
    stows.favouritePens.value = [
      ...stows.favouritePens.value,
      favourite.encode(),
    ];
  }

  static void remove(FavouritePen favourite) {
    stows.favouritePens.value = [
      for (final string in stows.favouritePens.value)
        if (tryDecode(string) != favourite) string,
    ];
  }

  /// A new pen of this type, with its usual options.
  Pen get pen => _factories[toolId]!();

  /// A pen of this type and size. Its color still has to be set.
  Pen createPen() {
    final pen = this.pen;
    pen.options.size = size.clamp(pen.sizeMin, pen.sizeMax);
    return pen;
  }

  String encode() =>
      jsonEncode({'t': toolId.id, 's': size, 'c': color.toARGB32()});

  static FavouritePen? tryDecode(String string) {
    final Object? json;
    try {
      json = jsonDecode(string);
    } on FormatException {
      return null;
    }
    if (json case {'t': final String id, 's': final num size, 'c': final int c}
        when size.isFinite && size > 0) {
      for (final toolId in _factories.keys) {
        if (toolId.id == id) {
          return FavouritePen(
            toolId: toolId,
            size: size.toDouble(),
            color: Color(c),
          );
        }
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is FavouritePen &&
      other.toolId == toolId &&
      other.size == size &&
      other.color.toARGB32() == color.toARGB32();

  @override
  int get hashCode => Object.hash(toolId, size, color.toARGB32());
}
