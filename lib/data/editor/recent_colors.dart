import 'package:flutter/widgets.dart';
import 'package:saber/components/toolbar/color_bar.dart';
import 'package:saber/data/prefs.dart';

/// The recently used colors of a note, as ARGB32 integers in strings.
class RecentColors {
  /// Entries that aren't integers, duplicates,
  /// and disagreements between the two lists are dropped.
  new({List<String>? positioned, List<String>? chronological}) {
    this.positioned.addAll(
      {...?positioned}.where((color) => int.tryParse(color) != null),
    );
    final order = {...?chronological}.where(this.positioned.contains).toList();
    this.chronological
      ..addAll(this.positioned.where((color) => !order.contains(color)))
      ..addAll(order);
  }

  /// Recent colors in reverse display order.
  /// When full, a new color takes the slot of an older color.
  final List<String> positioned = [];

  /// Recent colors ordered by usage:
  /// the oldest color is first / newest color is last.
  final List<String> chronological = [];

  /// Saves a recent color.
  void save(Color color) {
    if (stows.dontSavePresetColors.value) {
      // Only save custom colors, not the presets
      if (ColorBar.colorPresets.any((preset) => preset.color == color)) {
        return;
      }
    }

    final newColorString = color.toARGB32().toString();

    if (stows.pinnedColors.value.contains(newColorString)) {
      // do nothing, color is already pinned
    } else if (positioned.contains(newColorString)) {
      // if it's already a recent color, move it to the top
      chronological.remove(newColorString);
      chronological.add(newColorString);
    } else {
      final maxLength = stows.recentColorsLength.value;
      truncate(maxLength);
      if (positioned.length >= maxLength) {
        // if full, replace the oldest color with the new one
        final removedColorString = chronological.removeAt(0);
        chronological.add(newColorString);
        final removedColorPosition = positioned.indexOf(removedColorString);
        positioned[removedColorPosition] = newColorString;
      } else {
        // if not full, add the new color to the end
        chronological.add(newColorString);
        positioned.insert(0, newColorString);
      }
    }
  }

  /// Remove a color from the recent colors.
  void remove(Color color) {
    final colorString = color.toARGB32().toString();
    chronological.remove(colorString);

    // Swap-remove with first to preserve positions of other colors.
    final position = positioned.indexOf(colorString);
    if (position != -1) {
      if (position != 0) {
        positioned[position] = positioned[0];
      }
      positioned.removeAt(0);
    }
  }

  /// Removes the oldest color
  String _pop() {
    final removed = chronological.removeAt(0);
    positioned.remove(removed);
    return removed;
  }

  /// Truncates the recent colors lists to [length].
  void truncate(int length) {
    while (positioned.length > length) {
      _pop();
    }
  }
}
