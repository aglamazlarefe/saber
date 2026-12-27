import 'package:material_ui/material_ui.dart';
import 'package:saber/data/editor/recent_colors.dart';

/// [presets] (in ascending order), with the one closest to [current]
/// replaced by it so that the current size is always shown.
List<double> sizeSlots(List<double> presets, double current) {
  var closest = 0;
  for (var i = 1; i < presets.length; ++i) {
    if ((presets[i] - current).abs() < (presets[closest] - current).abs()) {
      closest = i;
    }
  }
  return [...presets]..[closest] = current;
}

/// Black, red and blue, giving way to the note's three newest colors
/// and to the [current] color, which is always one of them.
/// Picking one of the shown colors doesn't move the others around.
List<Color> colorSlots(RecentColors recentColors, Color? current) {
  final colors = <Color>[Colors.black, Colors.red, Colors.blue];
  final newest = recentColors.chronological.reversed.take(colors.length);
  final recent = [
    for (final colorString in recentColors.positioned.reversed)
      if (newest.contains(colorString)) Color(int.parse(colorString)),
  ];
  bool contains(List<Color> list, Color color) =>
      list.any((other) => other.toARGB32() == color.toARGB32());

  final free = [
    for (var i = 0; i < colors.length; ++i)
      if (!contains(recent, colors[i])) i,
  ];
  for (final color in recent) {
    if (!contains(colors, color)) colors[free.removeAt(0)] = color;
  }

  final opaque = current?.withAlpha(255);
  if (opaque != null && !contains(colors, opaque)) {
    colors[free.isEmpty ? colors.length - 1 : free.last] = opaque;
  }
  return colors;
}

/// A dot in the toolbar for a thickness, color or eraser size.
class ToolSlot extends StatelessWidget {
  const new({
    super.key,
    required this.tooltip,
    required this.selected,
    required this.diameter,
    this.color,
    required this.onPressed,
  });

  final String tooltip;
  final bool selected;
  final double diameter;
  final Color? color;
  final VoidCallback onPressed;

  static const double length = 40;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkResponse(
          onTap: onPressed,
          radius: length / 2,
          child: Container(
            width: length,
            height: length,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: .circle,
              color: selected
                  ? colorScheme.primary.withValues(alpha: 0.15)
                  : null,
              border: Border.all(
                color: selected ? colorScheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: Container(
              width: diameter,
              height: diameter,
              decoration: BoxDecoration(
                shape: .circle,
                color: color ?? colorScheme.onSurface,
                border: Border.all(
                  color: colorScheme.onSurface.withValues(alpha: 0.3),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
