import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/editor/recent_colors.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/_tool.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:sbn/tool_id.dart';

/// The colors last used in one note:
/// one for each type of pen, plus its [recent] colors.
///
/// The highlighter is the exception: all notes share its color,
/// which is in [Stows.lastHighlighterColor].
///
/// The pen objects (e.g. [Pen.currentPen]) are shared between editors,
/// so this is the source of truth for their colors: see [applyTo].
class NoteColors {
  new({RecentColors? recent}) : recent = recent ?? _OpaqueRecentColors();

  /// The colors picked in this note.
  /// Pens that aren't listed use [defaultColor].
  final Map<ToolId, Color> pens = {};

  final RecentColors recent;

  static const _penTypes = <ToolId>[
    .fountainPen,
    .ballpointPen,
    .brushPen,
    .feltTipPen,
    .pencil,
    .shapePen,
  ];

  static const defaultColor = Colors.black;

  Color colorOf(ToolId toolId) => toolId == .highlighter
      ? Color(stows.lastHighlighterColor.value).withAlpha(Highlighter.alpha)
      : pens[toolId] ?? defaultColor;

  void setColorOf(ToolId toolId, Color color) {
    if (toolId == .highlighter) {
      stows.lastHighlighterColor.value = color.withAlpha(255).toARGB32();
    } else {
      pens[toolId] = color;
    }
  }

  /// Gives the pens among [tools] the colors of this note.
  void applyTo(Iterable<Tool> tools) {
    for (final pen in tools.whereType<Pen>()) {
      pen.color = colorOf(pen.toolId);
    }
  }

  /// Reads the output of [toJson], ignoring missing or invalid values.
  factory fromJson(Object? json) {
    if (json is! Map) return NoteColors();

    final colors = NoteColors(
      recent: _OpaqueRecentColors(
        positioned: _stringList(json['recent']),
        chronological: _stringList(json['oldest']),
      ),
    );

    if (json['pens'] case final Map pens) {
      for (final toolId in _penTypes) {
        final value = switch (pens[toolId.id]) {
          final int value => value,
          final Int64 value => value.toInt(),
          _ => null,
        };
        if (value == null) continue;

        colors.pens[toolId] = Color(value);
      }
    }

    return colors;
  }

  static List<String> _stringList(Object? json) =>
      json is List ? json.whereType<String>().toList() : [];

  /// Returns null if everything is default, so that nothing needs saving.
  Map<String, dynamic>? toJson() {
    final changedPens = <String, dynamic>{
      for (final toolId in _penTypes)
        if (colorOf(toolId).toARGB32() != defaultColor.toARGB32())
          toolId.id: colorOf(toolId).toARGB32(),
    };

    if (changedPens.isEmpty && recent.positioned.isEmpty) return null;

    return {
      if (changedPens.isNotEmpty) 'pens': changedPens,
      if (recent.positioned.isNotEmpty) ...{
        'recent': recent.positioned,
        'oldest': recent.chronological,
      },
    };
  }
}

/// A pen's opacity isn't part of the color that's offered again later.
class _OpaqueRecentColors extends RecentColors {
  new({super.positioned, super.chronological});

  @override
  void save(Color color) => super.save(color.withValues(alpha: 1));
}
