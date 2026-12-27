import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:saber/components/canvas/_stroke.dart';
import 'package:saber/data/tools/stroke_properties.dart';
import 'package:sbn/has_size.dart';
import 'package:sbn/tool_id.dart';

void main() {
  group('forNewStroke', () {
    test('lowers the streamline for fountain and ballpoint pens', () {
      final options = StrokeOptions(size: 3, isComplete: false);
      expect(
        options.forNewStroke(ToolId.ballpointPen).streamline,
        handwritingStreamline,
      );
      expect(
        options.forNewStroke(ToolId.fountainPen).streamline,
        handwritingStreamline,
      );
    });

    test('keeps the streamline of other tools', () {
      final options = StrokeOptions(streamline: 0.1, isComplete: false);
      expect(options.forNewStroke(ToolId.pencil).streamline, 0.1);
      expect(options.forNewStroke(ToolId.highlighter).streamline, 0.1);
      expect(options.forNewStroke(ToolId.shapePen).streamline, 0.1);
    });

    test('does not change the original options', () {
      final options = StrokeOptions(size: 3, isComplete: false);
      options.forNewStroke(ToolId.ballpointPen);
      expect(options.streamline, StrokeOptions.defaultStreamline);
    });
  });

  group('saved streamline', () {
    test('new pen strokes store the streamline', () {
      final json = StrokeOptions(
        size: 3,
        isComplete: false,
      ).forNewStroke(ToolId.ballpointPen).toJson();
      expect(json['sl'], handwritingStreamline);
      expect(StrokeOptions.fromJson(json).streamline, handwritingStreamline);
    });

    test('old strokes without "sl" keep the default streamline', () {
      final options = StrokeOptions.fromJson({'s': 3.0});
      expect(options.streamline, StrokeOptions.defaultStreamline);
    });
  });

  group('livePath', () {
    test('is empty without points', () {
      final stroke = Stroke(
        color: Stroke.defaultColor,
        pressureEnabled: false,
        options: StrokeOptions(size: 3, isComplete: false),
        pageIndex: 0,
        page: const HasSize(Size(1000, 1400)),
        toolId: ToolId.ballpointPen,
      );
      expect(stroke.livePath.getBounds().isEmpty, isTrue);
    });

    test('covers the same area as the polygon while drawing', () {
      final stroke = Stroke(
        color: Stroke.defaultColor,
        pressureEnabled: false,
        options: StrokeOptions(size: 3, isComplete: false),
        pageIndex: 0,
        page: const HasSize(Size(1000, 1400)),
        toolId: ToolId.ballpointPen,
      );
      for (var i = 0; i < 30; i++) {
        stroke.addPoint(Offset(100.0 + i * 2, 100.0 + (i % 5) * 1.5));
      }

      final polygonPath = Path()..addPolygon(stroke.highQualityPolygon, true);
      final polygonBounds = polygonPath.getBounds();
      final liveBounds = stroke.livePath.getBounds();
      expect(liveBounds.isEmpty, isFalse);
      expect(liveBounds.left, closeTo(polygonBounds.left, 3));
      expect(liveBounds.top, closeTo(polygonBounds.top, 3));
      expect(liveBounds.right, closeTo(polygonBounds.right, 3));
      expect(liveBounds.bottom, closeTo(polygonBounds.bottom, 3));
    });
  });
}
