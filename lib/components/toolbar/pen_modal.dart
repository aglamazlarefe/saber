import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/toolbar/size_picker.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/tools/favourite_pen.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/data/tools/shape_pen.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:sbn/tool_id.dart';

/// The contents of the card for the pens and the shape pen.
class PenModal extends StatelessWidget {
  const new({
    super.key,
    required this.pen,
    required this.setTool,
    required this.onChanged,
    required this.setColor,
    required this.invert,
    required this.colorBar,
  });

  final Pen pen;

  /// Sets a pen to be the current pen.
  final void Function(Pen) setTool;

  /// Called after the size or a setting has changed.
  final VoidCallback onChanged;

  /// Sets the color of [pen], including its opacity.
  final ValueChanged<Color> setColor;
  final bool invert;
  final Widget colorBar;

  static const minOpacity = 0.1;

  @override
  Widget build(BuildContext context) {
    final isWritingPen = FavouritePen.supports(pen);
    final favourite = FavouritePen.of(pen);
    final isFavourite = isWritingPen && FavouritePen.all.contains(favourite);
    return Column(
      mainAxisSize: .min,
      spacing: 8,
      children: [
        if (isWritingPen) ...[
          Align(
            alignment: .centerRight,
            child: IconButton(
              tooltip: isFavourite
                  ? t.editor.penOptions.removeFavourite
                  : t.editor.penOptions.addFavourite,
              onPressed: () {
                isFavourite
                    ? FavouritePen.remove(favourite)
                    : FavouritePen.add(favourite);
                onChanged();
              },
              icon: Icon(isFavourite ? Icons.star : Icons.star_border),
            ),
          ),
          Wrap(
            alignment: .center,
            spacing: 4,
            children: [
              _PenSelector(
                isSelected: pen.toolId == ToolId.ballpointPen,
                onPressed: () => setTool(Pen.ballpointPen()),
                tooltip: t.editor.pens.ballpointPen,
                asset: 'assets/images/scribble_ballpoint.svg',
              ),
              _PenSelector(
                isSelected: pen.toolId == ToolId.fountainPen,
                onPressed: () => setTool(Pen.fountainPen()),
                tooltip: t.editor.pens.fountainPen,
                asset: 'assets/images/scribble_fountain.svg',
              ),
              _PenSelector(
                isSelected: pen.toolId == ToolId.feltTipPen,
                onPressed: () => setTool(Pen.feltTipPen()),
                tooltip: t.editor.pens.feltTipPen,
                asset: 'assets/images/scribble_felt.svg',
              ),
              _PenSelector(
                isSelected: pen.toolId == ToolId.brushPen,
                onPressed: () => setTool(Pen.brushPen()),
                tooltip: t.editor.pens.brushPen,
                asset: 'assets/images/scribble_brush.svg',
              ),
            ],
          ),
        ],
        _StrokePreview(
          color: pen.color.withInversion(invert),
          size: pen.options.size,
          background: Colors.white.withInversion(invert),
        ),
        FittedBox(
          fit: .scaleDown,
          child: SizePicker(axis: .horizontal, pen: pen, onChanged: onChanged),
        ),
        if (pen.supportsOpacity)
          Row(
            children: [
              Text('${(pen.color.a * 100).round()}%'),
              Expanded(
                child: Slider(
                  value: pen.color.a.clamp(minOpacity, 1),
                  min: minOpacity,
                  max: 1,
                  divisions: 18,
                  semanticFormatterCallback: (value) =>
                      '${t.editor.penOptions.opacity} '
                      '${(value * 100).round()}%',
                  onChanged: (value) =>
                      setColor(pen.color.withValues(alpha: value)),
                ),
              ),
            ],
          ),
        colorBar,
        if (pen is ShapePen || Pen.straightLine)
          SwitchListTile(
            contentPadding: .zero,
            title: Text(t.editor.penOptions.straightLine),
            value: Pen.straightLine,
            onChanged: (value) {
              Pen.straightLine = value;
              onChanged();
            },
          ),
        if (isWritingPen)
          SwitchListTile(
            contentPadding: .zero,
            title: Text(t.editor.penOptions.showFavourites),
            value: stows.showFavouritePens.value,
            onChanged: (value) {
              stows.showFavouritePens.value = value;
              onChanged();
            },
          ),
      ],
    );
  }
}

class _StrokePreview extends StatelessWidget {
  const new({
    required this.color,
    required this.size,
    required this.background,
  });

  final Color color;
  final double size;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      clipBehavior: .antiAlias,
      decoration: BoxDecoration(
        color: background,
        borderRadius: const .all(.circular(12)),
      ),
      child: CustomPaint(painter: _StrokePreviewPainter(color, size)),
    );
  }
}

class _StrokePreviewPainter extends CustomPainter {
  new(this.color, this.strokeWidth);

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.15, middle)
        ..cubicTo(
          size.width * 0.35,
          middle - 28,
          size.width * 0.65,
          middle + 28,
          size.width * 0.85,
          middle,
        ),
      Paint()
        ..color = color
        ..style = .stroke
        ..strokeCap = .round
        ..strokeWidth = min(strokeWidth, size.height * 0.75),
    );
  }

  @override
  bool shouldRepaint(_StrokePreviewPainter oldDelegate) =>
      color != oldDelegate.color || strokeWidth != oldDelegate.strokeWidth;
}

class const _PenSelector({
  required final bool isSelected,
  required final void Function() onPressed,
  required final String tooltip,
  required final String asset,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final color = isSelected ? colorScheme.primary : colorScheme.onSurface;
    return IconButton(
      onPressed: onPressed,
      isSelected: isSelected,
      style: IconButton.styleFrom(
        backgroundColor: isSelected
            ? colorScheme.primary.withValues(alpha: 0.15)
            : Colors.transparent,
        shape: const CircleBorder(),
      ),
      tooltip: tooltip,
      icon: SvgPicture.asset(
        asset,
        width: 32,
        height: 32 / 508 * 374,
        theme: SvgTheme(currentColor: color),
      ),
    );
  }
}
