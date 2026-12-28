import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:one_dollar_unistroke_recognizer/one_dollar_unistroke_recognizer.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_circle_stroke.dart';
import 'package:saber/components/canvas/_rectangle_stroke.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/extensions/color_extensions.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/data/tools/laser_pointer.dart';
import 'package:saber/data/tools/select.dart';
import 'package:saber/data/tools/shape_pen.dart';

/// Draws the finished strokes of a page: highlighters, then other strokes,
/// then tapes, then laser trails.
///
/// The stroke being written is drawn by [CanvasLivePainter], on a layer above
/// this one, so this layer is not repainted while a pen moves.
class CanvasPainter extends CustomPainter {
  const new({
    super.repaint,
    this.invert = false,
    required this.strokes,
    required this.strokesSnapshot,
    required this.laserStrokes,
    required this.liveStrokeInProgress,
    required this.currentSelection,
    required this.primaryColor,
    required this.page,
    required this.currentScale,
    this.interactiveTapes = false,
  });

  final bool invert;

  /// Whether tapes can be tapped and are see-through while revealed.
  /// Otherwise (e.g. in previews and exports), all of them are covered.
  final bool interactiveTapes;

  /// The page's strokes. This list is mutated in place.
  final List<Stroke> strokes;

  /// A copy of [strokes] taken when this painter was built, used to detect
  /// added and removed strokes in [shouldRepaint].
  final List<Stroke> strokesSnapshot;

  final List<LaserStroke> laserStrokes;

  /// Whether a stroke was being written when this painter was built.
  /// When it stops, the stroke moves into [strokes].
  final bool liveStrokeInProgress;

  final SelectResult? currentSelection;
  final Color primaryColor;
  final EditorPage page;
  final double currentScale;

  @override
  void paint(Canvas canvas, Size size) {
    final canvasRect = Offset.zero & size;

    _drawHighlighterStrokes(canvas, canvasRect);
    _drawNonHighlighterStrokes(canvas);
    _drawTapes(canvas);
    for (final stroke in laserStrokes) {
      _drawLaserStroke(canvas, stroke, invert, currentScale);
    }
  }

  /// Keeps taps on a tape from reaching the text and images below it.
  @override
  bool hitTest(Offset position) =>
      interactiveTapes && page.tapeAt(position) != null;

  @override
  bool shouldRepaint(CanvasPainter oldDelegate) {
    return invert != oldDelegate.invert ||
        // Strokes were added, removed or replaced since the last build
        !_sameStrokes(strokesSnapshot, oldDelegate.strokesSnapshot) ||
        // A stroke was just finished, so it has to appear here
        (oldDelegate.liveStrokeInProgress && !liveStrokeInProgress) ||
        // Laser strokes are always fading out, so always repaint if present
        laserStrokes.isNotEmpty ||
        oldDelegate.laserStrokes.isNotEmpty ||
        currentSelection != oldDelegate.currentSelection ||
        primaryColor != oldDelegate.primaryColor ||
        page != oldDelegate.page ||
        currentScale != oldDelegate.currentScale;
  }

  static bool _sameStrokes(List<Stroke> a, List<Stroke> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _drawHighlighterStrokes(Canvas canvas, Rect canvasRect) {
    final layerPaint = Paint()
      ..blendMode = invert ? BlendMode.lighten : BlendMode.darken
      ..color = Colors.white.withAlpha(Highlighter.alpha);
    bool needToRestoreCanvasLayer = false;

    Color? lastColor;
    for (final stroke in strokes) {
      if (stroke.toolId != .highlighter) continue;

      final color = stroke.color.withValues(alpha: 1).withInversion(invert);

      if (color != lastColor) {
        // new layer for each color
        if (needToRestoreCanvasLayer) canvas.restore();
        canvas.saveLayer(canvasRect, layerPaint);

        needToRestoreCanvasLayer = true;
        lastColor = color;
      }

      canvas.drawPath(_selectPath(stroke), Paint()..color = color);
    }

    if (needToRestoreCanvasLayer) canvas.restore();
  }

  void _drawNonHighlighterStrokes(Canvas canvas) {
    late final paint = Paint();

    for (final stroke in strokes) {
      if (stroke.toolId == .highlighter || stroke is TapeStroke) continue;

      var color = stroke.color.withInversion(invert);
      if (currentSelection?.strokes.contains(stroke) ?? false) {
        color = Color.lerp(color, primaryColor, 0.5)!;
      }

      paint.color = color;
      paint.shader = null;
      paint.maskFilter = null;
      if (stroke.toolId == .pencil) {
        if (shouldUsePencilShader(stroke.options.size)) {
          paint.color = Colors.white;
          paint.shader = page.pencilShader
            ..setFloat(0, color.r)
            ..setFloat(1, color.g)
            ..setFloat(2, color.b);
          paint.maskFilter = _getPencilMaskFilter(stroke.options.size);
        } else {
          // Fast imitation of pencil when zoomed out
          final background = invert ? Colors.black : Colors.white;
          paint.color = Color.lerp(background, color, 0.6)!;
        }
      }

      late final shapePaint = Paint()
        ..color = paint.color
        ..style = .stroke
        ..strokeWidth = stroke.options.size;

      if (stroke is CircleStroke) {
        canvas.drawCircle(stroke.center, stroke.radius, shapePaint);
      } else if (stroke is RectangleStroke) {
        final strokeSize = stroke.options.size;
        canvas.drawRRect(
          RRect.fromRectAndRadius(stroke.rect, Radius.circular(strokeSize / 4)),
          shapePaint,
        );
      } else {
        canvas.drawPath(_selectPath(stroke), paint);
      }
    }
  }

  void _drawTapes(Canvas canvas) {
    for (final tape in page.tapes) {
      var color = tape.color.withInversion(invert);
      if (currentSelection?.strokes.contains(tape) ?? false) {
        color = Color.lerp(color, primaryColor, 0.5)!;
      }

      final path = tape.highQualityPath;
      if (interactiveTapes && tape.revealed) {
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.15));
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: 0.7)
            ..style = .stroke
            ..strokeWidth = 2,
        );
      } else {
        canvas.drawPath(path, Paint()..color = color);
      }
    }
  }

  bool shouldUsePencilShader(double strokeSize) =>
      currentScale >= _zoomThreshold && (strokeSize * currentScale) >= 3;

  static const _zoomThreshold = 0.9;
  Path _selectPath(Stroke stroke) => _selectStrokePath(stroke, currentScale);
}

/// Draws the stroke being written, the detected shape, the selection and the
/// page indicator. It is drawn above [CanvasPainter], so it is repainted on
/// every pen move without repainting the finished strokes.
class CanvasLivePainter extends CustomPainter {
  const new({
    super.repaint,
    this.invert = false,
    required this.currentStroke,
    required this.currentSelection,
    required this.primaryColor,
    required this.page,
    required this.showPageIndicator,
    required this.pageIndex,
    required this.totalPages,
    required this.currentScale,
    required this.defaultTextStyle,
  });

  final bool invert;
  final Stroke? currentStroke;
  final SelectResult? currentSelection;
  final Color primaryColor;
  final EditorPage page;
  final bool showPageIndicator;
  final int pageIndex;
  final int totalPages;
  final double currentScale;
  final TextStyle defaultTextStyle;

  @override
  void paint(Canvas canvas, Size size) {
    _drawCurrentStroke(canvas);
    _drawDetectedShape(canvas);
    _drawSelection(canvas);
    _drawPageIndicator(canvas, size);
  }

  @override
  bool shouldRepaint(CanvasLivePainter oldDelegate) {
    return false ||
        // Current stroke is being drawn, so always repaint if present
        (currentStroke != null || oldDelegate.currentStroke != null) ||
        invert != oldDelegate.invert ||
        currentSelection != oldDelegate.currentSelection ||
        primaryColor != oldDelegate.primaryColor ||
        page != oldDelegate.page ||
        showPageIndicator != oldDelegate.showPageIndicator ||
        pageIndex != oldDelegate.pageIndex ||
        totalPages != oldDelegate.totalPages ||
        currentScale != oldDelegate.currentScale;
  }

  void _drawCurrentStroke(Canvas canvas) {
    if (currentStroke == null) return;

    if (currentStroke! is LaserStroke) {
      return _drawLaserStroke(
        canvas,
        currentStroke as LaserStroke,
        invert,
        currentScale,
      );
    }

    final color = currentStroke!.color.withInversion(invert);
    final paint = Paint();

    paint.color = color;
    paint.shader = null;
    paint.maskFilter = null;
    if (currentStroke!.toolId == .pencil) {
      paint.color = Colors.white;
      paint.shader = page.pencilShader
        ..setFloat(0, color.r)
        ..setFloat(1, color.g)
        ..setFloat(2, color.b);
      paint.maskFilter = _getPencilMaskFilter(currentStroke!.options.size);
    }

    // Current stroke always uses high quality
    canvas.drawPath(currentStroke!.livePath, paint);
  }

  void _drawDetectedShape(Canvas canvas) {
    final shape = ShapePen.detectedShape;
    if (shape == null) return;

    final color = currentStroke?.color.withInversion(invert) ?? Colors.black;
    final shapePaint = Paint()
      ..color = Color.lerp(color, primaryColor, 0.5)!.withValues(alpha: 0.7)
      ..style = .stroke
      ..strokeWidth = currentStroke?.options.size ?? 3;

    switch (shape.name) {
      case null:
        break;
      case DefaultUnistrokeNames.line:
        var (firstPoint, lastPoint) = shape.convertToLine();
        (firstPoint, lastPoint) = Stroke.snapLine(
          firstPoint is PointVector
              ? firstPoint
              : PointVector.fromOffset(offset: firstPoint),
          lastPoint is PointVector
              ? lastPoint
              : PointVector.fromOffset(offset: lastPoint),
        );
        canvas.drawLine(firstPoint, lastPoint, shapePaint);
      case DefaultUnistrokeNames.rectangle:
        final rect = shape.convertToRect();
        canvas.drawRect(rect, shapePaint);
      case DefaultUnistrokeNames.circle:
        final (center, radius) = shape.convertToCircle();
        canvas.drawCircle(center, radius, shapePaint);
      case DefaultUnistrokeNames.triangle:
      case DefaultUnistrokeNames.star:
        final polygon = shape.convertToCanonicalPolygon();
        canvas.drawPath(Path()..addPolygon(polygon, true), shapePaint);
    }
  }

  void _drawSelection(Canvas canvas) {
    if (currentSelection == null) return;

    // draw translucent fill
    canvas.drawPath(
      currentSelection!.path,
      Paint()..color = primaryColor.withValues(alpha: 0.1),
    );

    // draw dashed stroke
    canvas.drawPath(
      dashPath(
        currentSelection!.path,
        dashArray: CircularIntervalList([10, 10]),
      ),
      Paint()
        ..color = primaryColor
        ..strokeWidth = 3
        ..style = .stroke,
    );
  }

  static const double _pageIndicatorFontSize = 20;
  static const double _pageIndicatorPadding = 5;
  void _drawPageIndicator(Canvas canvas, Size pageSize) {
    if (!showPageIndicator) return;

    final style = ui.ParagraphStyle(
      textAlign: .end,
      textDirection: .ltr,
      maxLines: 1,
    );

    final builder = ui.ParagraphBuilder(style)
      ..pushStyle(
        ui.TextStyle(
          color: Colors.black.withInversion(invert).withValues(alpha: 0.5),
          fontSize: _pageIndicatorFontSize,
          fontFamily: defaultTextStyle.fontFamily,
          fontFamilyFallback: defaultTextStyle.fontFamilyFallback,
        ),
      )
      ..addText('${pageIndex + 1} / $totalPages');

    final paragraph = builder.build();
    paragraph.layout(
      ui.ParagraphConstraints(
        width: pageSize.width - 2 * _pageIndicatorPadding,
      ),
    );

    canvas.drawParagraph(
      paragraph,
      Offset(
        _pageIndicatorPadding,
        pageSize.height - _pageIndicatorPadding - _pageIndicatorFontSize * 1.2,
      ),
    );
  }
}

void _drawLaserStroke(
  Canvas canvas,
  LaserStroke stroke,
  bool invert,
  double currentScale,
) {
  canvas.drawPath(
    _selectStrokePath(stroke, currentScale),
    Paint()
      ..color = stroke.color.withInversion(invert)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.solid,
        stroke.options.size * 0.4,
      ),
  );
  canvas.drawPath(stroke.innerPath, Paint()..color = const Color(0xDDffffff));
}

MaskFilter _getPencilMaskFilter(double size) =>
    MaskFilter.blur(BlurStyle.normal, min(size * 0.2, 3));

Path _selectStrokePath(Stroke stroke, double currentScale) =>
    switch (currentScale) {
      < CanvasPainter._zoomThreshold => stroke.lowQualityPath,
      _ => stroke.highQualityPath,
    };
