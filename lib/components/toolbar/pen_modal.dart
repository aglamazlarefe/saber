import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/toolbar/size_picker.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/tools/pen.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:sbn/tool_id.dart';

/// The contents of the card for the pens and the shape pen.
class PenModal extends StatelessWidget {
  const new({
    super.key,
    required this.pen,
    required this.setTool,
    required this.onSizeChanged,
    required this.invert,
    required this.colorBar,
  });

  final Pen pen;

  /// Sets a pen to be the current pen.
  final void Function(Pen) setTool;
  final VoidCallback onSizeChanged;
  final bool invert;
  final Widget colorBar;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: .min,
      spacing: 8,
      children: [
        if (pen.toolId == ToolId.ballpointPen ||
            pen.toolId == ToolId.fountainPen)
          Row(
            mainAxisAlignment: .center,
            spacing: 16,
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
            ],
          ),
        _StrokePreview(
          color: pen.color.withInversion(invert),
          size: pen.options.size,
          background: Colors.white.withInversion(invert),
        ),
        FittedBox(
          fit: .scaleDown,
          child: SizePicker(
            axis: .horizontal,
            pen: pen,
            onChanged: onSizeChanged,
          ),
        ),
        colorBar,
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
